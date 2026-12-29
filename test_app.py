import unittest

import fakeredis

import app


class VoteTests(unittest.TestCase):
    def setUp(self):
        app.db = fakeredis.FakeRedis()
        self.c = app.app.test_client()

    def test_count(self):
        for n in [1, 2]:
            self.assertEqual(
                self.c.post("/api/vote", json={"topic": "Linux"}).json, {"Linux": n}
            )
        self.assertEqual(self.c.get("/api/vote").json, {"Linux": 2})

    def test_invalid(self):
        self.assertEqual(
            self.c.post("/api/vote", json={"topic": "Other"}).status_code, 400
        )

    def test_health(self):
        self.assertTrue(self.c.get("/health").json["ready"])

    def test_outage(self):
        app.db.ping = lambda: (_ for _ in ()).throw(app.RedisError())
        self.assertEqual(self.c.get("/health").status_code, 503)

    def test_metrics(self):
        self.c.get("/api/vote")
        self.assertIn(b"pulse_seconds_bucket", self.c.get("/metrics").data)
