"""Unit tests for dpt_client and server helpers (no real device required)."""

from __future__ import annotations

import base64
import tempfile
import unittest
from pathlib import Path
from unittest.mock import patch

import dpt_client
import server


class FakeDigitalPaper:
    def __init__(self, addr: str = "", id: str = ""):
        self.addr = addr
        self.serial = id
        self.authenticated = False
        self.entries = [
            {"entry_id": "f-root", "entry_type": "folder", "entry_path": "Document"},
            {"entry_id": "f-inbox", "entry_type": "folder", "entry_path": "Document/Inbox"},
            {
                "entry_id": "d-1",
                "entry_type": "document",
                "entry_path": "Document/Inbox/paper.pdf",
                "file_size": 1024,
                "modified_date": "2026-12-27T00:00:00Z",
            },
        ]
        self.uploaded: list[tuple[str, bytes]] = []
        self.put_calls: list[tuple[str, dict]] = []
        self.deleted_docs: list[str] = []
        self.deleted_folders: list[str] = []

    def authenticate(self, client_id: str, private_key: bytes):
        assert client_id == "fake-client-id"
        assert private_key == b"fake-key"
        self.authenticated = True

    def list_all(self):
        return list(self.entries)

    def new_folder(self, path: str):
        self.entries.append({"entry_id": f"f-{path}", "entry_type": "folder", "entry_path": path})

    def upload(self, file_obj, remote_path: str):
        self.uploaded.append((remote_path, file_obj.read()))

    def download(self, remote_path: str) -> bytes:
        return b"%PDF-1.7\nannotated\n"

    def _resolve_object_by_path(self, path: str):
        for e in self.entries:
            if e["entry_path"] == path:
                return e
        raise RuntimeError("not found")

    def _put_endpoint(self, endpoint: str, data: dict):
        self.put_calls.append((endpoint, data))

    def delete_document_by_id(self, entry_id: str):
        self.deleted_docs.append(entry_id)

    def delete_folder_by_id(self, entry_id: str):
        self.deleted_folders.append(entry_id)


class DPTMCPTests(unittest.TestCase):
    def setUp(self):
        self.tmp = tempfile.TemporaryDirectory()
        self.root = Path(self.tmp.name)
        self.cfg_dir = self.root / "dptrp1"
        self.cfg_dir.mkdir()
        (self.cfg_dir / "deviceid.dat").write_text("fake-client-id", encoding="utf-8")
        (self.cfg_dir / "privatekey.dat").write_bytes(b"fake-key")
        (self.cfg_dir / "config").write_text('DPT_ADDR="192.0.2.10"\n', encoding="utf-8")

        self.uploads_dir = self.root / "uploads"
        self.uploads_dir.mkdir()
        self.downloads_dir = self.root / "downloads"
        self.downloads_dir.mkdir()

        self.fake_dp = FakeDigitalPaper()

        def load_cfg():
            return dpt_client.DPTConfig(
                address="192.0.2.10",
                serial="",
                client_id_path=self.cfg_dir / "deviceid.dat",
                key_path=self.cfg_dir / "privatekey.dat",
                config_dir=self.cfg_dir,
            )

        self.client = dpt_client.DPTClient(
            config_loader=load_cfg,
            paper_factory=lambda **kw: self.fake_dp,
        )

    def tearDown(self):
        self.tmp.cleanup()

    def test_normalize_remote_path(self):
        self.assertEqual(dpt_client.normalize_remote_path(""), "Document")
        self.assertEqual(dpt_client.normalize_remote_path("Inbox"), "Document/Inbox")
        self.assertEqual(dpt_client.normalize_remote_path("/Document/Inbox/"), "Document/Inbox")
        with self.assertRaises(ValueError):
            dpt_client.normalize_remote_path("../secret")

    def test_list_library(self):
        res = self.client.list_library()
        self.assertEqual(res["document_count"], 1)
        self.assertIn("Document/Inbox", res["folders"])
        self.assertEqual(res["documents"][0]["name"], "paper.pdf")

    def test_upload_bytes_and_validation(self):
        res = self.client.upload_bytes(b"%PDF-1.4\nhello", "Papers", "test")
        self.assertTrue(res["uploaded"])
        self.assertEqual(res["remote_path"], "Document/Papers/test.pdf")
        self.assertEqual(self.fake_dp.uploaded[0][0], "Document/Papers/test.pdf")

        with self.assertRaises(ValueError):
            self.client.upload_bytes(b"not a pdf", "Papers", "bad.pdf")

    def test_rename_folder(self):
        res = self.client.rename_folder("Document/Inbox", "Reading")
        self.assertTrue(res["renamed"])
        self.assertEqual(res["new_path"], "Document/Reading")
        self.assertEqual(
            self.fake_dp.put_calls,
            [("/folders/f-inbox", {"folder_name": "Reading", "parent_folder_id": "f-root"})],
        )

    def test_delete_requires_confirm(self):
        with patch.object(server, "client", self.client):
            res = server.dpt_delete_document.fn("Document/Inbox/paper.pdf", confirm=False)
            self.assertFalse(res["deleted"])
            self.assertTrue(res["requires_confirmation"])
            self.assertEqual(self.fake_dp.deleted_docs, [])

            res2 = server.dpt_delete_document.fn("Document/Inbox/paper.pdf", confirm=True)
            self.assertTrue(res2["deleted"])
            self.assertEqual(self.fake_dp.deleted_docs, ["d-1"])

    def test_host_path_remapping_and_base64(self):
        pdf = self.uploads_dir / "sample.pdf"
        pdf.write_bytes(b"%PDF-1.7\nbody")
        with (
            patch.object(server, "UPLOADS_DIR", self.uploads_dir.resolve()),
            patch.object(server, "HOST_UPLOADS_DIR", "/Users/tester/Downloads"),
            patch.object(server, "client", self.client),
        ):
            resolved = server.resolve_upload_path("/Users/tester/Downloads/sample.pdf")
            self.assertEqual(resolved, pdf.resolve())

            b64 = base64.b64encode(b"%PDF-1.7\ninline").decode("ascii")
            res = server.dpt_upload_pdf_base64.fn(b64, "inline.pdf", "Inbox")
            self.assertEqual(res["remote_path"], "Document/Inbox/inline.pdf")


if __name__ == "__main__":
    unittest.main()
