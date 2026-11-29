#!/usr/bin/env python3
"""Bounded local SSDP discovery, without fetching remote URLs."""
import fcntl
import ipaddress
import json
import os
import socket
import sys
import tempfile
import time

CACHE = "/tmp/switchyard-ssdp.json"
LOCK = "/tmp/switchyard-ssdp.lock"
GROUP = ("239.255.255.250", 1900)
QUERY = (
    "M-SEARCH * HTTP/1.1\r\n"
    "HOST: 239.255.255.250:1900\r\n"
    'MAN: "ssdp:discover"\r\n'
    "MX: 1\r\nST: ssdp:all\r\n\r\n"
).encode("ascii")

def headers(packet):
    lines = packet.decode("utf-8", "replace").splitlines()
    if not lines or not lines[0].upper().startswith("HTTP/1.1 200"):
        return {}
    out = {}
    for line in lines[1:]:
        key, sep, value = line.partition(":")
        if sep:
            out[key.strip().lower()] = "".join(c for c in value.strip() if c.isprintable())[:120]
    return out

def scan(source, prefix):
    network = ipaddress.IPv4Network(f"{source}/{prefix}", strict=False)
    result = {}
    with socket.socket(socket.AF_INET, socket.SOCK_DGRAM) as sock:
        sock.bind((source, 0))
        sock.setsockopt(socket.IPPROTO_IP, socket.IP_MULTICAST_IF, socket.inet_aton(source))
        sock.setsockopt(socket.IPPROTO_IP, socket.IP_MULTICAST_TTL, 1)
        sock.sendto(QUERY, GROUP)
        deadline = time.monotonic() + 1.5
        while time.monotonic() < deadline and len(result) < 256:
            sock.settimeout(max(0.01, deadline - time.monotonic()))
            try:
                packet, peer = sock.recvfrom(8192)
            except socket.timeout:
                break
            if ipaddress.IPv4Address(peer[0]) not in network or peer[0] == source:
                continue
            h = headers(packet)
            if not h:
                continue
            entry = result.setdefault(peer[0], {"server": "", "types": []})
            if h.get("server"):
                entry["server"] = h["server"]
            if h.get("st") and h["st"] not in entry["types"] and len(entry["types"]) < 16:
                entry["types"].append(h["st"])
    return result

def main():
    source = str(ipaddress.IPv4Address(sys.argv[1]))
    prefix = int(sys.argv[2])
    with open(LOCK, "a") as lock:
        try:
            fcntl.flock(lock, fcntl.LOCK_EX | fcntl.LOCK_NB)
        except BlockingIOError:
            return
        try:
            if time.time() - os.stat(CACHE).st_mtime < 60:
                return
        except FileNotFoundError:
            pass
        result = scan(source, prefix)
        fd, tmp = tempfile.mkstemp(prefix="switchyard-ssdp-", dir="/tmp")
        try:
            with os.fdopen(fd, "w") as stream:
                json.dump({"at": int(time.time()), "devices": result}, stream)
            os.replace(tmp, CACHE)
        finally:
            if os.path.exists(tmp):
                os.unlink(tmp)

if __name__ == "__main__":
    main()
