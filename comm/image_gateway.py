#!/usr/bin/env python3
"""Stable OpenAI-compatible image facade for Open WebUI.

Listens on :7862 and forwards to whichever local sd-server is up:
  - Qwen Image Edit :7861 (preferred if both are briefly up)
  - Qwen Image      :7860

Chat models keep calling WebUI generate_image; WebUI always talks to :7862.
"""
from __future__ import annotations

import argparse
import http.client
import json
import sys
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer
from typing import Optional

EDIT_PORT = 7861
IMAGE_PORT = 7860
HOP_BY_HOP = {
    "connection",
    "keep-alive",
    "proxy-authenticate",
    "proxy-authorization",
    "te",
    "trailers",
    "transfer-encoding",
    "upgrade",
    "host",
    "content-length",
}


def backend_healthy(port: int, timeout: float = 1.5) -> bool:
    conn = None
    try:
        conn = http.client.HTTPConnection("127.0.0.1", port, timeout=timeout)
        conn.request("GET", "/v1/models")
        resp = conn.getresponse()
        resp.read()
        return 200 <= resp.status < 400
    except OSError:
        return False
    finally:
        if conn is not None:
            conn.close()


def pick_backend() -> Optional[int]:
    if backend_healthy(EDIT_PORT):
        return EDIT_PORT
    if backend_healthy(IMAGE_PORT):
        return IMAGE_PORT
    return None


class GatewayHandler(BaseHTTPRequestHandler):
    protocol_version = "HTTP/1.1"
    timeout = 600

    def log_message(self, fmt: str, *args) -> None:
        sys.stderr.write("%s - %s\n" % (self.address_string(), fmt % args))

    def do_GET(self) -> None:
        if self.path.split("?", 1)[0] in ("/health", "/gateway/health"):
            port = pick_backend()
            body = json.dumps(
                {
                    "ok": port is not None,
                    "backend_port": port,
                    "edit_up": backend_healthy(EDIT_PORT),
                    "image_up": backend_healthy(IMAGE_PORT),
                }
            ).encode("utf-8")
            self.send_response(200)
            self.send_header("Content-Type", "application/json")
            self.send_header("Content-Length", str(len(body)))
            self.end_headers()
            self.wfile.write(body)
            return
        self._proxy()

    def do_POST(self) -> None:
        self._proxy()

    def do_HEAD(self) -> None:
        self._proxy()

    def do_OPTIONS(self) -> None:
        self._proxy()

    def _proxy(self) -> None:
        port = pick_backend()
        if port is None:
            body = json.dumps(
                {"error": "no image backend on :7860 or :7861"}
            ).encode("utf-8")
            self.send_response(503)
            self.send_header("Content-Type", "application/json")
            self.send_header("Content-Length", str(len(body)))
            self.end_headers()
            if self.command != "HEAD":
                self.wfile.write(body)
            return

        length = int(self.headers.get("Content-Length", "0") or 0)
        payload = self.rfile.read(length) if length > 0 else b""
        headers = {
            k: v
            for k, v in self.headers.items()
            if k.lower() not in HOP_BY_HOP
        }
        headers["Host"] = f"127.0.0.1:{port}"
        headers["Content-Length"] = str(len(payload))
        headers["Connection"] = "close"

        conn = http.client.HTTPConnection("127.0.0.1", port, timeout=600)
        try:
            conn.request(self.command, self.path, body=payload, headers=headers)
            resp = conn.getresponse()
            data = resp.read()
            self.send_response(resp.status, resp.reason)
            for key, value in resp.getheaders():
                if key.lower() in HOP_BY_HOP:
                    continue
                self.send_header(key, value)
            self.send_header("Content-Length", str(len(data)))
            self.send_header("X-Image-Backend-Port", str(port))
            self.end_headers()
            if self.command != "HEAD":
                self.wfile.write(data)
        except OSError as exc:
            body = json.dumps({"error": f"backend :{port} failed: {exc}"}).encode(
                "utf-8"
            )
            self.send_response(502)
            self.send_header("Content-Type", "application/json")
            self.send_header("Content-Length", str(len(body)))
            self.end_headers()
            if self.command != "HEAD":
                self.wfile.write(body)
        finally:
            conn.close()


def main() -> None:
    parser = argparse.ArgumentParser()
    parser.add_argument("--host", default="0.0.0.0")
    parser.add_argument("--port", type=int, default=7862)
    args = parser.parse_args()
    httpd = ThreadingHTTPServer((args.host, args.port), GatewayHandler)
    print(f"image gateway listening on http://{args.host}:{args.port}", flush=True)
    print("  edit  -> 127.0.0.1:7861", flush=True)
    print("  image -> 127.0.0.1:7860", flush=True)
    try:
        httpd.serve_forever()
    except KeyboardInterrupt:
        pass
    finally:
        httpd.server_close()


if __name__ == "__main__":
    main()
