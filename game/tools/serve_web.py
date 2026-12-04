"""Sert la version Web exportée en local pour la tester dans un navigateur.

Usage : python3 tools/serve_web.py [dossier] [port]
        (par défaut ../build/web et 8765, puis ouvrir http://127.0.0.1:8765/)

La version Web est exportée sans threads : aucun en-tête COOP/COEP n'est requis,
comme sur GitHub Pages.
"""
import http.server
import os
import socketserver
import sys

root = sys.argv[1] if len(sys.argv) > 1 else os.path.join(os.path.dirname(__file__), "..", "..", "build", "web")
port = int(sys.argv[2]) if len(sys.argv) > 2 else 8765
os.chdir(root)


class Handler(http.server.SimpleHTTPRequestHandler):
    extensions_map = {
        **http.server.SimpleHTTPRequestHandler.extensions_map,
        ".wasm": "application/wasm",
        ".js": "text/javascript",
    }

    def log_message(self, *args):
        pass


socketserver.TCPServer.allow_reuse_address = True
try:
    server = socketserver.ThreadingTCPServer(("127.0.0.1", port), Handler)
except OSError as err:
    sys.exit(f"Impossible d'écouter sur le port {port} ({err.strerror}) : un autre serveur l'occupe-t-il déjà ?")
with server:
    print(f"Version Web servie sur http://127.0.0.1:{port}/ (Ctrl+C pour arrêter)")
    server.serve_forever()
