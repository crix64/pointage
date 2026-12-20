# outils/test_verifier_journal.py
# Tests de l'outil de vérification : python outils/test_verifier_journal.py
import copy
import importlib.util
import os
import unittest

_spec = importlib.util.spec_from_file_location(
    "verifier_journal", os.path.join(os.path.dirname(os.path.abspath(__file__)), "verifier_journal.py"))
v = importlib.util.module_from_spec(_spec)
_spec.loader.exec_module(v)


def journal():
    g = v.genesis("2026-12-21")
    p0 = {"index": 0, "date": "2026-12-21T07:15:03Z", "latitude": 43.4832115,
          "longitude": -1.5586631, "accuracy": 12.34, "previousHash": g}
    p0["hash"] = v.sha256_hex(v.canonical(p0).encode())
    p1 = {"index": 1, "date": "2026-12-21T07:30:01Z", "latitude": 43.49,
          "longitude": -1.47, "accuracy": 5.0, "previousHash": p0["hash"]}
    p1["hash"] = v.sha256_hex(v.canonical(p1).encode())
    return {"dayKey": "2026-12-21", "genesisHash": g, "points": [p0, p1]}


class VerifierTests(unittest.TestCase):
    def test_vecteurs_identiques_a_l_app(self):
        j = journal()
        # Mêmes valeurs que PointageTests/JournalTests.swift
        self.assertEqual(j["genesisHash"], "179f97382b08911bf67e02c46c9b97eb2f60155c15c6721fb754a25eff96ce60")
        self.assertEqual(j["points"][0]["hash"], "8f5905daea4edcc0f436cbf00481ae89f3b37495df83ff90894cd933fe7ff9b5")
        self.assertEqual(j["points"][1]["hash"], "183df73a158b78b5755b2423d8dd0e9cc19ea0fe7c84d5e7a57e156668199d42")
        self.assertEqual(v.verify(j), [])

    def test_point_modifie(self):
        j = journal()
        j["points"][0]["latitude"] = 43.5
        self.assertTrue(v.verify(j))

    def test_point_supprime(self):
        j = journal()
        del j["points"][0]
        self.assertTrue(v.verify(j))

    def test_adresse_hors_empreinte(self):
        j = copy.deepcopy(journal())
        j["points"][0]["address"] = "1 rue X"
        self.assertEqual(v.verify(j), [])


if __name__ == "__main__":
    unittest.main()
