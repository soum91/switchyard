import importlib.util
import pathlib
import unittest
ROOT = pathlib.Path(__file__).resolve().parents[1]
spec = importlib.util.spec_from_file_location("ssdp", ROOT / "router/ssdp.py")
ssdp = importlib.util.module_from_spec(spec)
spec.loader.exec_module(ssdp)

class DiscoveryTests(unittest.TestCase):
    def test_dashboard_does_not_run_client_discovery(self):
        plugin = (ROOT / "router/switchyard").read_text()
        status = plugin.split("function status() {", 1)[1].split("function wifiConfig()", 1)[0]
        self.assertNotIn("clientList(", status)
        self.assertNotIn("enrichClients(", status)
        self.assertIn("cachedClientCount()", status)
        self.assertIn("clientMetadata(map, order, discover)", plugin)

    def test_ucode_status_helper_declaration_order(self):
        plugin = (ROOT / "router/switchyard").read_text()
        start = plugin.index("function cachedClientCount(")
        for helper in ("readTrim", "readJSON", "num", "bg"):
            self.assertLess(plugin.index("function " + helper + "("), start)
        self.assertLess(start, plugin.index("function status()"))

    def test_scan_has_bounded_fallbacks(self):
        plugin = (ROOT / "router/switchyard").read_text()
        scan = plugin.split("function scan(a) {", 1)[1].split("function kick(a)", 1)[0]
        self.assertIn("iwScan(dev, 6)", scan)
        self.assertIn("iwScan(alt, 4)", scan)
        self.assertIn("iwScanCache(dev)", scan)
        self.assertIn("source: 'cache'", scan)
        self.assertNotIn("wifi reload", scan)
        self.assertIn("command -v timeout", plugin)
        self.assertLess(plugin.index("function bounded("), plugin.index("function iwScan("))

    def test_response(self):
        self.assertEqual(ssdp.headers(b"HTTP/1.1 200 OK\r\nST: urn:schemas-upnp-org:device:MediaRenderer:1\r\nSERVER: Example\r\n")["server"], "Example")

    def test_invalid_packet(self):
        self.assertEqual(ssdp.headers(b"NOTIFY * HTTP/1.1\r\nSERVER: Fake"), {})

    def test_bound_header(self):
        self.assertEqual(len(ssdp.headers(b"HTTP/1.1 200 OK\r\nSERVER: " + b"x" * 500)["server"]), 120)

if __name__ == "__main__":
    unittest.main()
