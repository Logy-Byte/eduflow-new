import os
import unittest
from typing import List, Tuple
import httpx

from app.core.cpanel.cpanel_service import CpanelService


class _FakeTransport(httpx.AsyncBaseTransport):
    def __init__(self):
        self.calls: List[Tuple[str, str, str]] = []

    async def handle_async_request(self, request: httpx.Request) -> httpx.Response:
        self.calls.append((request.method, str(request.url), request.headers.get("x-api-key", "")))
        return httpx.Response(200, json={"ok": True, "domain": "portal.school.edu"})


class CpanelServiceTests(unittest.IsolatedAsyncioTestCase):
    def setUp(self):
        self.orig_key = os.environ.get("CPANELFLOW_API_KEY")
        self.orig_url = os.environ.get("CPANELFLOW_SVC")

    def tearDown(self):
        if self.orig_key is None:
            os.environ.pop("CPANELFLOW_API_KEY", None)
        else:
            os.environ["CPANELFLOW_API_KEY"] = self.orig_key
        if self.orig_url is None:
            os.environ.pop("CPANELFLOW_SVC", None)
        else:
            os.environ["CPANELFLOW_SVC"] = self.orig_url

    async def test_skips_when_unconfigured(self):
        os.environ.pop("CPANELFLOW_API_KEY", None)
        svc = CpanelService()
        res = await svc.provision_custom_domain("portal.school.edu")
        self.assertFalse(res["ok"])
        self.assertTrue(res.get("skipped"))

    async def test_provisions_and_deprovisions_when_configured(self):
        os.environ["CPANELFLOW_API_KEY"] = "key-edu"
        os.environ["CPANELFLOW_SVC"] = "http://cpanelflow-backend:8000"
        svc = CpanelService()
        transport = _FakeTransport()
        svc._transport = transport

        res = await svc.provision_custom_domain("portal.school.edu", topdomain="eduflow.logybyte.in")
        self.assertTrue(res["ok"])
        self.assertEqual(transport.calls[0][0], "POST")
        self.assertIn("/domains/custom/provision", transport.calls[0][1])
        self.assertEqual(transport.calls[0][2], "key-edu")

        res2 = await svc.deprovision_custom_domain("portal.school.edu")
        self.assertTrue(res2["ok"])
        self.assertIn("/domains/custom/deprovision", transport.calls[1][1])


if __name__ == "__main__":
    unittest.main()
