#!/usr/bin/env python3
"""Dynamic local TCP proxy for the Mac service on the home network.

Binds to the Mac's current private LAN IPv4 address (auto-detected; can be
overridden with TOA_LAN_HOST) on port 49374, and forwards raw TCP to the local
service on 127.0.0.1:49374. If the LAN address changes (DHCP/router change),
the listener rebinds automatically.
"""
import os
import re
import select
import signal
import socket
import socketserver
import subprocess
import sys
import threading
import time

LISTEN_PORT = int(os.environ.get("TOA_LAN_PORT", "49374"))
TARGET_HOST = os.environ.get("TOA_TARGET_HOST", "127.0.0.1")
TARGET_PORT = int(os.environ.get("TOA_TARGET_PORT", "49374"))


def log(message: str) -> None:
    print(f"[{time.strftime('%Y-%m-%d %H:%M:%S')}] {message}", flush=True)


def is_private_ipv4(ip: str) -> bool:
    parts = ip.split(".")
    if len(parts) != 4 or not all(p.isdigit() for p in parts):
        return False
    octets = [int(p) for p in parts]
    if not all(0 <= o <= 255 for o in octets):
        return False
    a, b = octets[0], octets[1]
    return a == 10 or (a == 192 and b == 168) or (a == 172 and 16 <= b <= 31) or (a == 169 and b == 254)


def detect_lan_ipv4():
    try:
        output = subprocess.check_output(["/sbin/ifconfig"], text=True, errors="ignore")
    except Exception:
        return None
    candidates = []
    interface_up = False
    for line in output.splitlines():
        if re.match(r"^[a-zA-Z0-9_.-]+:", line):
            interface_up = "flags=" in line and "UP" in line and "LOOPBACK" not in line
            continue
        if not interface_up:
            continue
        match = re.search(r"\binet (\d+\.\d+\.\d+\.\d+)\b", line)
        if match:
            ip = match.group(1)
            if ip != "127.0.0.1" and is_private_ipv4(ip):
                candidates.append(ip)
    if not candidates:
        return None
    for prefix in ("192.168.", "10.", "172.", "169.254."):
        for ip in candidates:
            if ip.startswith(prefix):
                return ip
    return candidates[0]


def current_listen_host():
    configured = os.environ.get("TOA_LAN_HOST", "").strip()
    if configured and configured.lower() != "auto":
        return configured
    return detect_lan_ipv4()


class ProxyHandler(socketserver.BaseRequestHandler):
    def handle(self) -> None:
        try:
            upstream = socket.create_connection((TARGET_HOST, TARGET_PORT), timeout=10)
        except OSError:
            return
        self.request.setblocking(False)
        upstream.setblocking(False)
        sockets = [self.request, upstream]
        try:
            while True:
                readable, _, exceptional = select.select(sockets, [], sockets, 300)
                if exceptional:
                    break
                if not readable:
                    continue
                for source in readable:
                    try:
                        data = source.recv(65536)
                    except (BlockingIOError, InterruptedError):
                        continue
                    except OSError:
                        return
                    if not data:
                        return
                    destination = upstream if source is self.request else self.request
                    view = memoryview(data)
                    while view:
                        try:
                            sent = destination.send(view)
                            view = view[sent:]
                        except BlockingIOError:
                            select.select([], [destination], [], 30)
                        except OSError:
                            return
        finally:
            for sock in sockets:
                try:
                    sock.close()
                except OSError:
                    pass


class ProxyServer(socketserver.ThreadingTCPServer):
    allow_reuse_address = True
    daemon_threads = True

    def server_bind(self) -> None:
        self.socket.setsockopt(socket.SOL_SOCKET, socket.SO_REUSEADDR, 1)
        super().server_bind()


def run() -> None:
    stop = threading.Event()

    def handle_signal(_signum, _frame):
        stop.set()

    signal.signal(signal.SIGTERM, handle_signal)
    signal.signal(signal.SIGINT, handle_signal)

    host = None
    server = None
    while not stop.is_set():
        desired = current_listen_host()
        if desired != host:
            if server is not None:
                server.server_close()
                server = None
            host = desired
            if host is None:
                log("waiting for a private LAN IPv4 address")
                time.sleep(2)
                continue
            try:
                server = ProxyServer((host, LISTEN_PORT), ProxyHandler)
                server.timeout = 1.0
                log(f"listening on {host}:{LISTEN_PORT} -> {TARGET_HOST}:{TARGET_PORT}")
            except OSError as error:
                log(f"cannot bind {host}:{LISTEN_PORT}: {error}; retrying")
                host = None
                server = None
                time.sleep(5)
                continue
        if server is None:
            time.sleep(2)
            continue
        try:
            server.handle_request()
        except OSError:
            pass
    if server is not None:
        server.server_close()


if __name__ == "__main__":
    run()
