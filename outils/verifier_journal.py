#!/usr/bin/env python3
# outils/verifier_journal.py
# Vérifie un fichier de preuve Pointage (JSON) : chaîne d'empreintes SHA-256 intacte,
# et affiche l'empreinte du fichier (à comparer avec celle du mail).
#
# Usage (Windows PowerShell ou autre) :
#   python outils/verifier_journal.py Pointage_2026-12-21_preuve.json.txt
#   python outils/verifier_journal.py Pointage_2026-12-21.json --pdf Pointage_2026-12-21.pdf
import argparse
import hashlib
import json
import sys


def sha256_hex(data: bytes) -> str:
    return hashlib.sha256(data).hexdigest()


def genesis(day_key: str) -> str:
    return sha256_hex(f"POINTAGE|v1|{day_key}".encode("utf-8"))


def canonical(point: dict) -> str:
    # Doit rester identique à ChainHash.canonical (Pointage/Model/Journal.swift).
    return "|".join([
        str(point["index"]),
        point["date"],
        "%.6f" % point["latitude"],
        "%.6f" % point["longitude"],
        "%.1f" % point["accuracy"],
        point["previousHash"],
    ])


def verify(journal: dict) -> list:
    """Renvoie la liste des erreurs (vide si tout est bon)."""
    errors = []
    day_key = journal["dayKey"]
    if journal.get("genesisHash") != genesis(day_key):
        errors.append("Premier maillon (genesisHash) incorrect pour ce jour.")
    previous = journal.get("genesisHash")
    for i, point in enumerate(journal.get("points", [])):
        if point["index"] != i:
            errors.append(f"Point {i} : index {point['index']} inattendu (point supprimé ou inséré ?).")
        if point["previousHash"] != previous:
            errors.append(f"Point {i} : n'est pas relié au point précédent.")
        expected = sha256_hex(canonical(point).encode("utf-8"))
        if point["hash"] != expected:
            errors.append(f"Point {i} ({point['date']}) : données modifiées.")
        previous = point["hash"]
    return errors


def main() -> int:
    parser = argparse.ArgumentParser(description="Vérifie un journal Pointage.")
    parser.add_argument("json", help="Fichier de preuve JSON (.json ou .json.txt)")
    parser.add_argument("--pdf", help="PDF du même jour, pour afficher son empreinte")
    args = parser.parse_args()

    with open(args.json, "rb") as f:
        raw = f.read()
    journal = json.loads(raw.decode("utf-8"))

    print(f"Journal du {journal['dayKey']} — {journal.get('ownerName', '')}")
    print(f"Points GPS : {len(journal.get('points', []))}")
    print(f"SHA-256 du fichier JSON : {sha256_hex(raw)}")
    if args.pdf:
        with open(args.pdf, "rb") as f:
            print(f"SHA-256 du PDF          : {sha256_hex(f.read())}")

    errors = verify(journal)
    if errors:
        print("\nCHAÎNE ROMPUE :")
        for e in errors:
            print("  - " + e)
        return 1
    last = journal["points"][-1]["hash"] if journal.get("points") else journal["genesisHash"]
    print(f"Dernier maillon         : {last}")
    print("\nChaîne intègre ✓ (compare les empreintes ci-dessus avec celles du mail)")
    return 0


if __name__ == "__main__":
    sys.exit(main())
