import importlib.util
import pathlib
import unittest
ROOT = pathlib.Path(__file__).resolve().parents[1]
spec = importlib.util.spec_from_file_location("ssdp", ROOT / "router/ssdp.py")
ssdp = importlib.util.module_from_spec(spec)
spec.loader.exec_module(ssdp)

class DiscoveryTests(unittest.TestCase):
    def test_response(self):
        self.assertEqual(ssdp.headers(b"HTTP/1.1 200 OK\r\nST: urn:schemas-upnp-org:device:MediaRenderer:1\r\nSERVER: Example\r\n")["server"], "Example")

    def test_invalid_packet(self):
        self.assertEqual(ssdp.headers(b"NOTIFY * HTTP/1.1\r\nSERVER: Fake"), {})

    def test_bound_header(self):
        self.assertEqual(len(ssdp.headers(b"HTTP/1.1 200 OK\r\nSERVER: " + b"x" * 500)["server"]), 120)

if __name__ == "__main__":
    unittest.main()
