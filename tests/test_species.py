"""Tests for species configuration and dual-assembly helpers (config/species.yaml)."""
from __future__ import annotations

from pathlib import Path

import yaml

from whale.species import (
    assemblies,
    assembly_role,
    check_assemblies,
    deposited_names,
    lead_assembly,
    repository_url,
    resource_name,
    species_name,
    taxid,
)

REPO = Path(__file__).resolve().parents[1]


def test_species_config_matches_virginica():
    assert species_name(REPO) == "Crassostrea virginica"
    assert taxid(REPO) == "6565"
    assert deposited_names(REPO) == ["Crassostrea virginica"]
    assert resource_name(REPO) == "Virginica Genomics"
    assert repository_url(REPO) == "https://github.com/RobertsLab/project-virginica-genomics"


def test_dual_assembly_order_and_roles():
    asms = assemblies(REPO)
    assert asms == ["GCF_002022765.2", "GCF_053477285.1"]
    assert lead_assembly(REPO) == "GCF_002022765.2"
    assert check_assemblies(REPO) == ["GCF_053477285.1"]
    assert assembly_role("GCF_002022765.2", REPO) == "lead"
    assert assembly_role("GCF_053477285.1", REPO) == "check"
    assert assembly_role("GCF_963853765.1", REPO) is None


def test_genome_assemblies_yaml_consistent_with_species_yaml():
    reg = yaml.safe_load((REPO / "data/reference/genome_assemblies.yaml").read_text())
    by_acc = {a["ncbi_assembly_accession"]: a for a in reg["assemblies"]}
    assert by_acc[lead_assembly(REPO)]["default"] is True
    for chk in check_assemblies(REPO):
        assert by_acc[chk]["check"] is True
    for acc in assemblies(REPO):
        assert str(by_acc[acc]["ncbi_taxid"]) == taxid(REPO)
        assert by_acc[acc]["species"] == species_name(REPO)


def test_no_c_gigas_constants_in_src():
    forbidden = ("29159", "GCF_963853765", "Magallana gigas", "Crassostrea gigas", "project-white-whale")
    for py in (REPO / "src" / "whale").rglob("*.py"):
        text = py.read_text()
        for token in forbidden:
            assert token not in text, f"{py.relative_to(REPO)} still mentions {token!r}"
