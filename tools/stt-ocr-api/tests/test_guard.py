"""Tests de la garde (cle API et taille) sans modele ni reseau.

Lancement, depuis tools/stt-ocr-api : python -m unittest discover -s tests
"""
import asyncio
import sys
import unittest
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent.parent))

from app.guard import Guard  # noqa: E402

KEY = b"k" * 40
MAX = 100


class Reply:
    def __init__(self):
        self.status = None
        self.body = b""

    async def send(self, message):
        if message["type"] == "http.response.start":
            self.status = message["status"]
        elif message["type"] == "http.response.body":
            self.body += message.get("body", b"")


async def reading_app(scope, receive, send):
    """Une appli qui lit tout le corps, puis repond 200.

    Si le corps est tronque (garde), elle repond 400 comme FastAPI sur un
    multipart invalide : la garde doit alors le remplacer par un 413.
    """
    total, ended = 0, False
    while not ended:
        message = await receive()
        total += len(message.get("body", b""))
        ended = not message.get("more_body", False)
    status = 200 if total >= 1 else 400
    await send({"type": "http.response.start", "status": status, "headers": []})
    await send({"type": "http.response.body", "body": f"lu={total}".encode()})


def call(path, headers, chunks):
    """Appelle la garde ; chunks = morceaux du corps envoyes un par un."""
    guard = Guard(reading_app, KEY, MAX)
    reply = Reply()
    queue = list(chunks) or [b""]

    async def receive():
        body = queue.pop(0)
        return {"type": "http.request", "body": body, "more_body": bool(queue)}

    scope = {"type": "http", "path": path, "headers": headers}
    asyncio.run(guard(scope, receive, reply.send))
    return reply


def with_key(extra=()):
    return [(b"x-api-key", KEY), *extra]


class GuardTest(unittest.TestCase):
    def test_sans_cle_401(self):
        self.assertEqual(call("/stt", [], [b"x"]).status, 401)

    def test_mauvaise_cle_401(self):
        self.assertEqual(call("/ocr", [(b"x-api-key", b"nope")], [b"x"]).status, 401)

    def test_cle_non_ascii_401_sans_erreur(self):
        reply = call("/stt", [(b"x-api-key", "clé".encode())], [b"x"])
        self.assertEqual(reply.status, 401)

    def test_cle_valide_passe(self):
        reply = call("/stt", with_key(), [b"abc"])
        self.assertEqual(reply.status, 200)

    def test_health_est_publique(self):
        self.assertEqual(call("/health", [], [b"x"]).status, 200)

    def test_toute_autre_route_est_protegee(self):
        # Une route ajoutee plus tard n'est pas publique par oubli.
        self.assertEqual(call("/nouvelle-route", [], [b"x"]).status, 401)
        self.assertEqual(call("/stt/", [], [b"x"]).status, 401)

    def test_content_length_trop_grand_413(self):
        headers = with_key([(b"content-length", str(MAX + 1).encode())])
        self.assertEqual(call("/stt", headers, [b"x"]).status, 413)

    def test_corps_par_morceaux_trop_gros_413(self):
        # Pas de Content-Length : seuls les octets recus comptent.
        reply = call("/stt", with_key(), [b"a" * 60, b"a" * 60])
        self.assertEqual(reply.status, 413)
        self.assertIn(b"trop gros", reply.body)

    def test_exactement_la_limite_passe(self):
        self.assertEqual(call("/stt", with_key(), [b"a" * MAX]).status, 200)

    def test_un_octet_de_trop_413(self):
        self.assertEqual(call("/stt", with_key(), [b"a" * (MAX + 1)]).status, 413)

    def test_la_cle_est_verifiee_avant_la_lecture_du_corps(self):
        lu = []

        async def receive():
            lu.append(1)
            return {"type": "http.request", "body": b"x", "more_body": False}

        reply = Reply()
        scope = {"type": "http", "path": "/stt", "headers": []}
        asyncio.run(Guard(reading_app, KEY, MAX)(scope, receive, reply.send))
        self.assertEqual(reply.status, 401)
        self.assertEqual(lu, [])


if __name__ == "__main__":
    unittest.main()
