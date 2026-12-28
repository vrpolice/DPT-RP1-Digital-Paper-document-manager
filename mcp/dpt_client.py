"""Thread-safe wrapper around dpt-rp1-py for the DPT-RP1 MCP Server.

Reuses the ~/.dptrp1/config, deviceid.dat, and privatekey.dat layout from
DPT-RP1-Digital-Paper-document-manager, along with its Unicode NFC matching
and folder-rename behavior.
"""

from __future__ import annotations

import io
import os
import posixpath
import threading
import unicodedata
from dataclasses import dataclass
from pathlib import Path
from typing import Any

from dptrp1.dptrp1 import DigitalPaper

ROOT_FOLDER = "Document"


@dataclass
class DPTConfig:
    address: str
    serial: str
    client_id_path: Path
    key_path: Path
    config_dir: Path


def _parse_kv_config(config_file: Path) -> dict[str, str]:
    values: dict[str, str] = {}
    if not config_file.is_file():
        return values
    for raw_line in config_file.read_text(encoding="utf-8", errors="ignore").splitlines():
        line = raw_line.strip()
        if not line or line.startswith("#") or "=" not in line:
            continue
        key, val = line.split("=", 1)
        key = key.strip()
        val = val.strip()
        if (val.startswith('"') and val.endswith('"')) or (
            val.startswith("'") and val.endswith("'")
        ):
            val = val[1:-1]
        values[key] = val
    return values


def load_dpt_config() -> DPTConfig:
    """Load config from mounted ~/.dptrp1/config with env var overrides."""
    config_dir = Path(os.environ.get("DPT_CONFIG_DIR", "/data/dptrp1")).expanduser()
    parsed = _parse_kv_config(config_dir / "config")

    address = os.environ.get("DPT_ADDR", "").strip() or parsed.get("DPT_ADDR", "").strip()
    serial = os.environ.get("DPT_SERIAL", "").strip() or parsed.get("DPT_SERIAL", "").strip()

    # Inside Docker, config file may contain host macOS paths like /Users/xxx/.dptrp1/deviceid.dat.
    # Prefer env override, then standard filenames inside config_dir, then parsed path if it exists.
    def resolve_cred(env_name: str, cfg_key: str, default_name: str) -> Path:
        env_val = os.environ.get(env_name, "").strip()
        if env_val:
            return Path(env_val).expanduser()
        in_dir = config_dir / default_name
        if in_dir.is_file():
            return in_dir
        cfg_val = parsed.get(cfg_key, "").strip()
        if cfg_val:
            candidate = Path(cfg_val).expanduser()
            if candidate.is_file():
                return candidate
        return in_dir

    client_id_path = resolve_cred("DPT_CLIENT_ID", "CLIENT_ID", "deviceid.dat")
    key_path = resolve_cred("DPT_KEY", "KEY", "privatekey.dat")

    return DPTConfig(
        address=address,
        serial=serial,
        client_id_path=client_id_path,
        key_path=key_path,
        config_dir=config_dir,
    )


def normalize_remote_path(remote_path: str | None) -> str:
    """Normalize a remote path so it always lives under Document/ and has no traversal."""
    raw = (remote_path or "").strip().replace("\\", "/").strip("/")
    if not raw or raw == ROOT_FOLDER:
        return ROOT_FOLDER
    parts = [p for p in raw.split("/") if p]
    if any(p in (".", "..") or "\x00" in p for p in parts):
        raise ValueError("远程路径不能包含 '.'、'..' 或空字符。")
    if parts[0] != ROOT_FOLDER:
        parts.insert(0, ROOT_FOLDER)
    return "/".join(parts)


def validate_folder_name(name: str) -> str:
    cleaned = (name or "").strip()
    if not cleaned or cleaned in (".", "..") or any(c in cleaned for c in ("/", "\\", "\x00")):
        raise ValueError("文件夹名称不能为空，且不能包含斜杠。")
    if len(cleaned) > 255:
        raise ValueError("文件夹名称不能超过 255 个字符。")
    return cleaned


def validate_pdf_filename(name: str) -> str:
    cleaned = posixpath.basename((name or "").strip().replace("\\", "/"))
    if not cleaned or cleaned in (".", "..") or "\x00" in cleaned:
        raise ValueError("文件名无效。")
    if not cleaned.lower().endswith(".pdf"):
        cleaned = f"{cleaned}.pdf"
    if len(cleaned) > 255:
        raise ValueError("文件名不能超过 255 个字符。")
    return cleaned


class DPTClient:
    """Serialized client for Sony DPT-RP1.

    DPT-RP1's auth endpoint drops existing session cookies on concurrent logins,
    so every device operation acquires a process-wide reentrant lock.
    """

    def __init__(self, config_loader=load_dpt_config, paper_factory=DigitalPaper):
        self._load_config = config_loader
        self._paper_factory = paper_factory
        self._lock = threading.RLock()

    def _connect(self) -> tuple[Any, DPTConfig]:
        cfg = self._load_config()
        if not cfg.client_id_path.is_file() or not cfg.key_path.is_file():
            raise RuntimeError(
                f"缺少设备凭据：{cfg.client_id_path} 或 {cfg.key_path}。"
                "请确认已将宿主机的 ~/.dptrp1 目录挂载到容器的 /data/dptrp1。"
            )
        if not cfg.address and not cfg.serial:
            raise RuntimeError(
                "未配置电子纸地址（DPT_ADDR）。在 macOS Docker 中 mDNS 自动发现通常不可用，"
                "请在 .env 或 ~/.dptrp1/config 中设置固定的 DPT_ADDR（设备局域网 IP）。"
            )

        kwargs: dict[str, Any] = {}
        if cfg.address:
            kwargs["addr"] = cfg.address
        elif cfg.serial:
            kwargs["id"] = cfg.serial

        try:
            dp = self._paper_factory(**kwargs)
            client_id = cfg.client_id_path.read_text(encoding="utf-8").strip()
            private_key = cfg.key_path.read_bytes()
            dp.authenticate(client_id, private_key)
            return dp, cfg
        except Exception as exc:
            msg = str(exc)
            if any(k in msg for k in ("Connection refused", "Failed to establish", "Max retries", "timed out")):
                raise RuntimeError(
                    f"无法连接电子纸（{cfg.address or cfg.serial}）。"
                    "请确认电子纸已唤醒、开启 Wi-Fi，且与 Mac mini 在同一局域网内。"
                ) from exc
            if any(k in msg for k in ("401", "403", "HMAC", "auth")):
                raise RuntimeError(
                    "电子纸认证失败。请检查 ~/.dptrp1/deviceid.dat 和 privatekey.dat 是否有效。"
                ) from exc
            raise RuntimeError(f"连接电子纸失败：{msg}") from exc

    @staticmethod
    def _entry_by_path(dp: Any, remote_path: str, entry_type: str) -> dict[str, Any]:
        target = normalize_remote_path(remote_path)
        entries = [e for e in dp.list_all() if e.get("entry_type") == entry_type]
        exact = [e for e in entries if e.get("entry_path") == target]
        if len(exact) == 1:
            return exact[0]

        normalized = unicodedata.normalize("NFC", target)
        matches = [
            e for e in entries
            if unicodedata.normalize("NFC", e.get("entry_path", "")) == normalized
        ]
        if len(matches) == 1:
            return matches[0]
        if len(matches) > 1:
            raise RuntimeError(f"设备上存在多个匹配路径 {target} 的条目，已中止操作。")
        raise RuntimeError(f"在电子纸上未找到路径：{target}")

    def status(self) -> dict[str, Any]:
        cfg = self._load_config()
        info: dict[str, Any] = {
            "address": cfg.address or None,
            "serial": cfg.serial or None,
            "credentials_ready": cfg.client_id_path.is_file() and cfg.key_path.is_file(),
            "reachable": False,
        }
        if not info["credentials_ready"]:
            info["error"] = "缺少 deviceid.dat 或 privatekey.dat"
            return info
        with self._lock:
            try:
                dp, _ = self._connect()
                entries = dp.list_all()
                info["reachable"] = True
                info["document_count"] = sum(
                    1 for e in entries if e.get("entry_type") == "document"
                )
                info["folder_count"] = sum(
                    1 for e in entries if e.get("entry_type") == "folder"
                )
                if hasattr(dp, "get_battery"):
                    try:
                        info["battery"] = dp.get_battery()
                    except Exception:
                        pass
            except Exception as exc:
                info["error"] = str(exc)
        return info

    def list_library(self, folder: str | None = None) -> dict[str, Any]:
        folder_filter = normalize_remote_path(folder) if folder else None
        with self._lock:
            dp, _ = self._connect()
            entries = dp.list_all()

        folders = {ROOT_FOLDER}
        documents: list[dict[str, Any]] = []
        for entry in entries:
            entry_path = entry.get("entry_path", "")
            if not entry_path:
                continue
            norm = normalize_remote_path(entry_path)
            etype = entry.get("entry_type")
            if etype == "folder":
                folders.add(norm)
            elif etype == "document" and norm.lower().endswith(".pdf"):
                parent = posixpath.dirname(norm)
                if folder_filter and parent != folder_filter and not parent.startswith(f"{folder_filter}/"):
                    continue
                documents.append(
                    {
                        "path": norm,
                        "name": posixpath.basename(norm),
                        "folder": parent,
                        "size_bytes": entry.get("file_size"),
                        "modified": entry.get("modified_date"),
                    }
                )

        folder_list = sorted(folders)
        if folder_filter:
            folder_list = [
                f for f in folder_list
                if f == folder_filter or f.startswith(f"{folder_filter}/")
            ]
        documents.sort(key=lambda d: d["path"])
        return {
            "folder_filter": folder_filter,
            "folders": folder_list,
            "documents": documents,
            "document_count": len(documents),
        }

    def upload_bytes(
        self,
        pdf_bytes: bytes,
        remote_folder: str = ROOT_FOLDER,
        remote_filename: str = "document.pdf",
    ) -> dict[str, Any]:
        if not pdf_bytes.startswith(b"%PDF-"):
            raise ValueError("文件内容不是有效的 PDF（缺少 %PDF- 文件头）。")
        folder = normalize_remote_path(remote_folder)
        filename = validate_pdf_filename(remote_filename)
        remote_path = f"{folder}/{filename}"

        with self._lock:
            dp, _ = self._connect()
            if folder != ROOT_FOLDER:
                dp.new_folder(folder)
            dp.upload(io.BytesIO(pdf_bytes), remote_path)

        return {
            "uploaded": True,
            "remote_path": remote_path,
            "size_bytes": len(pdf_bytes),
        }

    def download_bytes(self, remote_path: str) -> bytes:
        target = normalize_remote_path(remote_path)
        with self._lock:
            dp, _ = self._connect()
            self._entry_by_path(dp, target, "document")
            return dp.download(target)

    def create_folder(self, remote_path: str) -> dict[str, Any]:
        target = normalize_remote_path(remote_path)
        if target == ROOT_FOLDER:
            return {"created": False, "remote_path": ROOT_FOLDER, "note": "根文件夹已存在。"}
        with self._lock:
            dp, _ = self._connect()
            dp.new_folder(target)
        return {"created": True, "remote_path": target}

    def rename_folder(self, remote_path: str, new_name: str) -> dict[str, Any]:
        source = normalize_remote_path(remote_path)
        if source == ROOT_FOLDER:
            raise ValueError("根文件夹不能重命名。")
        clean_name = validate_folder_name(new_name)
        parent_path = posixpath.dirname(source)
        target = f"{parent_path}/{clean_name}"
        if source == target:
            return {"renamed": False, "old_path": source, "new_path": target}

        with self._lock:
            dp, _ = self._connect()
            folder = self._entry_by_path(dp, source, "folder")
            parent = (
                dp._resolve_object_by_path(parent_path)
                if parent_path == ROOT_FOLDER
                else self._entry_by_path(dp, parent_path, "folder")
            )
            dp._put_endpoint(
                f'/folders/{folder["entry_id"]}',
                data={"folder_name": clean_name, "parent_folder_id": parent["entry_id"]},
            )
        return {"renamed": True, "old_path": source, "new_path": target}

    def delete_document(self, remote_path: str) -> dict[str, Any]:
        target = normalize_remote_path(remote_path)
        with self._lock:
            dp, _ = self._connect()
            entry = self._entry_by_path(dp, target, "document")
            dp.delete_document_by_id(entry["entry_id"])
        return {"deleted": True, "remote_path": target}

    def delete_folder(self, remote_path: str) -> dict[str, Any]:
        target = normalize_remote_path(remote_path)
        if target == ROOT_FOLDER:
            raise ValueError("根文件夹不能删除。")
        with self._lock:
            dp, _ = self._connect()
            entry = self._entry_by_path(dp, target, "folder")
            dp.delete_folder_by_id(entry["entry_id"])
        return {"deleted": True, "remote_path": target}
