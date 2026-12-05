"""Tests des routes avec de faux modeles : ni torch ni poids ne sont necessaires.

Il faut les dependances de requirements.in plus httpx (pip install httpx).
Sans elles, les tests sont ignores. Lancement, depuis tools/stt-ocr-api :
python -m unittest discover -s tests
"""
import asyncio
import io
import os
import sys
import threading
import unittest
from pathlib import Path
from unittest import mock

sys.path.insert(0, str(Path(__file__).resolve().parent.parent))
os.environ.setdefault("API_KEY", "k" * 40)

try:
    import numpy as np
    import soundfile as sf
    from fastapi.testclient import TestClient
    from PIL import Image

    from app import config, main, models

    HAVE_DEPS = True
except ImportError:
    HAVE_DEPS = False

KEY = {"X-API-Key": "k" * 40}


def wav(rate=16000, seconds=1.0, channels=1):
    buf = io.BytesIO()
    samples = np.zeros((int(rate * seconds), channels), dtype="float32")
    sf.write(buf, samples, rate, format="WAV", subtype="PCM_16")
    return buf.getvalue()


def png(size=(40, 20)):
    buf = io.BytesIO()
    Image.new("RGB", size, "white").save(buf, "PNG")
    return buf.getvalue()


@unittest.skipUnless(HAVE_DEPS, "dependances de l'API absentes")
class ApiTest(unittest.TestCase):
    def setUp(self):
        self.loaded = []
        self.audio = []
        self.images = []
        self.lock_held = []

        def loader(name):
            def load():
                self.loaded.append(name)
                return name
            return load

        def asr(bundle, audio, language):
            self.audio.append((audio, language))
            return "texte"

        def ocr(bundle, image):
            self.images.append(image)
            return "texte ocr", False

        patches = [
            mock.patch.dict(models._LOADERS, {"asr": loader("asr"), "ocr": loader("ocr")}),
            mock.patch.object(main, "manager", models.ModelManager()),
            mock.patch.object(main, "_asr_infer", asr),
            mock.patch.object(main, "_ocr_infer", ocr),
        ]
        for p in patches:
            p.start()
            self.addCleanup(p.stop)
        client = TestClient(main.app, headers=KEY)
        client.__enter__()
        self.addCleanup(client.__exit__, None, None, None)
        self.client = client

    def stt(self, data, **form):
        return self.client.post("/stt", files={"file": ("a.wav", data)}, data=form)

    def ocr(self, data):
        return self.client.post("/ocr", files={"file": ("a.png", data)})

    # --- auth, bout en bout --------------------------------------------------
    def test_sans_cle_401_et_health_publique(self):
        bare = TestClient(main.app)
        self.assertEqual(bare.post("/stt", files={"file": ("a.wav", wav())}).status_code, 401)
        self.assertEqual(bare.get("/health").status_code, 200)

    # --- /stt ----------------------------------------------------------------
    def test_stt_convertit_en_mono_16k(self):
        r = self.stt(wav(rate=48000, seconds=1.0, channels=2))
        self.assertEqual(r.status_code, 200)
        self.assertEqual(r.json(), {"text": "texte"})
        audio, language = self.audio[0]
        self.assertEqual(audio.ndim, 1)
        self.assertAlmostEqual(len(audio), 16000, delta=2)
        self.assertEqual(language, "auto")

    def test_stt_refuse_ce_qui_nest_pas_un_wav(self):
        buf = io.BytesIO()
        sf.write(buf, np.zeros(1600, dtype="float32"), 16000, format="FLAC")
        self.assertEqual(self.stt(buf.getvalue()).status_code, 415)
        self.assertEqual(self.stt(b"pas de l'audio").status_code, 415)
        self.assertEqual(self.loaded, [])  # refus avant tout chargement de modele

    def test_stt_audio_trop_long_413(self):
        with mock.patch.object(config, "MAX_AUDIO_SECONDS", 1):
            self.assertEqual(self.stt(wav(seconds=2.0)).status_code, 413)

    def test_stt_frequence_premiere_refusee_sans_filtre_geant(self):
        # 99991 est premier : le filtre de reechantillonnage ferait 10^6 coefficients.
        self.assertEqual(self.stt(wav(rate=99991, seconds=0.01)).status_code, 415)

    def test_stt_langue(self):
        self.assertEqual(self.stt(wav(), language="fr-FR").status_code, 200)
        self.assertEqual(self.audio[-1][1], "fr-FR")
        # Un champ vide est traite comme absent par le serveur : valeur par defaut "auto".
        for bad in ("xx_yy", "fr-FR\n", "fr FR"):
            self.assertEqual(self.stt(wav(), language=bad).status_code, 422, repr(bad))

    # --- /ocr ----------------------------------------------------------------
    def test_ocr_ok_et_pas_de_champ_truncated(self):
        r = self.ocr(png())
        self.assertEqual(r.status_code, 200)
        self.assertEqual(r.json(), {"text": "texte ocr"})
        self.assertEqual(self.images[0].mode, "RGB")

    def test_ocr_signale_un_texte_coupe(self):
        with mock.patch.object(main, "_ocr_infer", lambda b, i: ("debut", True)):
            self.assertEqual(self.ocr(png()).json(), {"text": "debut", "truncated": True})

    def test_ocr_applique_l_orientation_exif(self):
        exif = Image.Exif()
        exif[0x0112] = 6  # photo prise a la verticale
        buf = io.BytesIO()
        Image.new("RGB", (40, 20), "white").save(buf, "JPEG", exif=exif)
        self.assertEqual(self.ocr(buf.getvalue()).status_code, 200)
        self.assertEqual(self.images[0].size, (20, 40))

    def test_ocr_refus_image_illisible_ou_non_prevue(self):
        self.assertEqual(self.ocr(b"pas une image").status_code, 415)
        ppm = io.BytesIO()
        Image.new("RGB", (4, 4)).save(ppm, "PPM")
        self.assertEqual(self.ocr(ppm.getvalue()).status_code, 415)
        data = png((200, 200))
        self.assertEqual(self.ocr(data[: len(data) // 2]).status_code, 415)  # PNG tronque, pas de 500

    def test_ocr_image_trop_grande_413(self):
        with mock.patch.object(config, "MAX_IMAGE_PIXELS", 100):
            self.assertEqual(self.ocr(png((20, 20))).status_code, 413)

    # --- file d'attente et modeles -------------------------------------------
    def test_un_seul_modele_en_memoire(self):
        self.stt(wav())
        self.ocr(png())
        self.assertEqual(self.loaded, ["asr", "ocr"])
        self.assertEqual(self.client.get("/health").json()["loaded"], "ocr")

    def test_503_quand_la_file_est_pleine(self):
        with mock.patch.object(config, "MAX_PENDING", 0):
            r = self.stt(wav())
        self.assertEqual(r.status_code, 503)
        self.assertEqual(r.headers["retry-after"], "30")

    def test_le_decodage_se_fait_sous_le_verrou(self):
        real = main._decode_wav

        def spy(upload):
            self.lock_held.append(main.manager._lock.locked())
            return real(upload)

        with mock.patch.object(main, "_decode_wav", spy):
            self.assertEqual(self.stt(wav()).status_code, 200)
        self.assertEqual(self.lock_held, [True])


@unittest.skipUnless(HAVE_DEPS, "dependances de l'API absentes")
class ManagerTest(unittest.TestCase):
    def test_le_verrou_reste_pris_si_le_client_abandonne(self):
        async def scenario():
            manager = models.ModelManager()
            started, release = threading.Event(), threading.Event()

            def job(bundle):
                started.set()
                release.wait(5)
                return "fini"

            with mock.patch.dict(models._LOADERS, {"asr": lambda: "asr"}):
                task = asyncio.ensure_future(manager.run("asr", job))
                while not started.is_set():
                    await asyncio.sleep(0.01)
                task.cancel()
                with self.assertRaises(asyncio.CancelledError):
                    await task
                # Le thread tourne encore : un autre appel ne doit pas pouvoir charger un modele.
                self.assertTrue(manager._lock.locked())
                release.set()
                for _ in range(100):
                    if not manager._lock.locked():
                        break
                    await asyncio.sleep(0.01)
                self.assertFalse(manager._lock.locked())

        asyncio.run(scenario())


if __name__ == "__main__":
    unittest.main()
