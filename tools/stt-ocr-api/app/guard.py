"""Garde ASGI : cle API et taille maximale, avant toute lecture du corps.

Elle tourne avant FastAPI, donc une requete sans cle valide n'est jamais lue.
La taille est comptee sur les octets reellement recus : on ne se fie pas a
Content-Length, qu'un client peut mentir ou omettre (transfert par morceaux).
"""
import json
import secrets

# Tout est protege, sauf ces routes : une route ajoutee plus tard n'est jamais publique par oubli.
PUBLIC_PATHS = {"/health"}


def _json_response(status: int, detail: str, extra_headers=()):
    body = json.dumps({"detail": detail}).encode()
    start = {
        "type": "http.response.start",
        "status": status,
        "headers": [
            (b"content-type", b"application/json"),
            (b"content-length", str(len(body)).encode()),
            *extra_headers,
        ],
    }
    return start, {"type": "http.response.body", "body": body}


class Guard:
    def __init__(self, app, api_key: bytes, max_bytes: int):
        self.app = app
        self.api_key = api_key
        self.max_bytes = max_bytes

    async def __call__(self, scope, receive, send):
        if scope["type"] != "http" or scope["path"] in PUBLIC_PATHS:
            return await self.app(scope, receive, send)

        headers = dict(scope["headers"])
        provided = headers.get(b"x-api-key", b"")
        # compare_digest sur des octets : pas d'erreur sur les caracteres non ASCII.
        if not secrets.compare_digest(provided, self.api_key):
            start, body = _json_response(401, "Cle API invalide ou absente.")
            await send(start)
            return await send(body)

        declared = headers.get(b"content-length", b"")
        if declared.isdigit() and int(declared) > self.max_bytes:
            return await self._too_large(send)

        received = 0
        exceeded = False
        responded = False

        async def limited_receive():
            nonlocal received, exceeded
            if exceeded:
                return {"type": "http.request", "body": b"", "more_body": False}
            message = await receive()
            if message["type"] == "http.request":
                received += len(message.get("body", b""))
                if received > self.max_bytes:
                    exceeded = True
                    return {"type": "http.request", "body": b"", "more_body": False}
            return message

        async def guarded_send(message):
            nonlocal responded
            # FastAPI transforme l'erreur de lecture du corps tronque en 400 :
            # on la remplace par un 413 clair.
            if exceeded:
                if not responded:
                    responded = True
                    await self._too_large(send)
                return
            await send(message)

        await self.app(scope, limited_receive, guarded_send)

    async def _too_large(self, send):
        mib = self.max_bytes // (1024 * 1024)
        start, body = _json_response(413, f"Fichier trop gros (maximum {mib} Mio).")
        await send(start)
        await send(body)
