"""Docker-friendly Streamable HTTP MCP Server for Sony DPT-RP1 Digital Paper."""

from __future__ import annotations

import base64
import os
import posixpath
from pathlib import Path
from typing import Any
from urllib.parse import unquote, urlparse

import httpx
from fastmcp import FastMCP
from starlette.requests import Request
from starlette.responses import JSONResponse

from dpt_client import DPTClient, ROOT_FOLDER, normalize_remote_path, validate_pdf_filename

UPLOADS_DIR = Path(os.environ.get("UPLOADS_DIR", "/data/uploads")).resolve()
DOWNLOADS_DIR = Path(os.environ.get("DOWNLOADS_DIR", "/data/downloads")).resolve()
HOST_UPLOADS_DIR = os.environ.get("HOST_UPLOADS_DIR", "").strip().rstrip("/")
HOST_DOWNLOADS_DIR = os.environ.get("HOST_DOWNLOADS_DIR", "").strip().rstrip("/")
MAX_PDF_BYTES = int(os.environ.get("MAX_PDF_MB", "200")) * 1024 * 1024

mcp = FastMCP(
    name="dpt-rp1",
    instructions=(
        "Manage and transfer PDF documents to a Sony DPT-RP1 Digital Paper device on the local network. "
        "All remote paths live under Document/. Always ask the user for confirmation before calling "
        "dpt_delete_document or dpt_delete_folder with confirm=True."
    ),
)

client = DPTClient()


def resolve_upload_path(path_str: str) -> Path:
    """Resolve a relative path, container path, or mapped host path inside UPLOADS_DIR."""
    raw = (path_str or "").strip()
    if not raw:
        raise ValueError("请提供本地 PDF 文件路径。")

    # Transparently remap macOS host paths (e.g. /Users/alice/Downloads/a.pdf -> /data/uploads/a.pdf)
    if HOST_UPLOADS_DIR and (raw == HOST_UPLOADS_DIR or raw.startswith(f"{HOST_UPLOADS_DIR}/")):
        rel = raw[len(HOST_UPLOADS_DIR):].lstrip("/")
        candidate = (UPLOADS_DIR / rel).resolve()
    else:
        p = Path(raw)
        candidate = p.resolve() if p.is_absolute() else (UPLOADS_DIR / p).resolve()

    try:
        candidate.relative_to(UPLOADS_DIR)
    except ValueError as exc:
        hint = f"（宿主机映射目录：{HOST_UPLOADS_DIR}）" if HOST_UPLOADS_DIR else ""
        raise ValueError(
            f"文件路径不在允许的上传目录 {UPLOADS_DIR} 内{hint}：{path_str}"
        ) from exc

    if not candidate.is_file():
        raise FileNotFoundError(f"找不到文件：{candidate}")
    if candidate.suffix.lower() != ".pdf":
        raise ValueError("Sony DPT-RP1 仅支持上传 PDF 文件（.pdf）。")
    if candidate.stat().st_size > MAX_PDF_BYTES:
        raise ValueError(f"文件过大，超过限制（{MAX_PDF_BYTES // (1024 * 1024)} MB）。")
    return candidate


def _host_download_path(container_path: Path) -> str | None:
    if not HOST_DOWNLOADS_DIR:
        return None
    rel = container_path.relative_to(DOWNLOADS_DIR).as_posix()
    return f"{HOST_DOWNLOADS_DIR}/{rel}"


@mcp.custom_route("/health", methods=["GET"])
async def health_check(_request: Request) -> JSONResponse:
    return JSONResponse({"status": "ok", "service": "dpt-rp1-mcp"})


@mcp.tool()
def dpt_status() -> dict[str, Any]:
    """Check DPT-RP1 configuration, credentials, connectivity, and library summary."""
    result = client.status()
    result["uploads_dir"] = str(UPLOADS_DIR)
    result["downloads_dir"] = str(DOWNLOADS_DIR)
    if HOST_UPLOADS_DIR:
        result["host_uploads_dir"] = HOST_UPLOADS_DIR
    if HOST_DOWNLOADS_DIR:
        result["host_downloads_dir"] = HOST_DOWNLOADS_DIR
    return result


@mcp.tool()
def dpt_list_library(folder: str | None = None) -> dict[str, Any]:
    """List folders and PDF documents on the Sony DPT-RP1.

    Args:
        folder: Optional remote folder filter (e.g. 'Document/Inbox' or 'Inbox').
    """
    return client.list_library(folder=folder)


@mcp.tool()
def dpt_upload_local_pdf(
    local_path: str,
    remote_folder: str = ROOT_FOLDER,
    remote_filename: str | None = None,
) -> dict[str, Any]:
    """Upload a local PDF file from the mounted uploads folder to the DPT-RP1.

    Args:
        local_path: File path inside the mounted uploads directory (or its mapped host path).
        remote_folder: Target folder on the device (defaults to 'Document').
        remote_filename: Optional target filename on the device (defaults to local basename).
    """
    file_path = resolve_upload_path(local_path)
    filename = validate_pdf_filename(remote_filename or file_path.name)
    return client.upload_bytes(
        file_path.read_bytes(),
        remote_folder=remote_folder,
        remote_filename=filename,
    )


@mcp.tool()
def dpt_upload_pdf_from_url(
    url: str,
    remote_folder: str = ROOT_FOLDER,
    remote_filename: str | None = None,
) -> dict[str, Any]:
    """Download a PDF from an HTTP/HTTPS URL (such as an arXiv PDF) and upload it to the DPT-RP1.

    Args:
        url: Direct HTTP/HTTPS URL to a PDF document.
        remote_folder: Target folder on the device (defaults to 'Document').
        remote_filename: Optional filename on the device (auto-derived from URL if omitted).
    """
    parsed = urlparse((url or "").strip())
    if parsed.scheme not in ("http", "https") or not parsed.netloc:
        raise ValueError("仅支持有效的 http:// 或 https:// PDF 链接。")

    with httpx.Client(follow_redirects=True, timeout=120.0) as http:
        with http.stream("GET", url) as resp:
            resp.raise_for_status()
            chunks: list[bytes] = []
            total = 0
            for chunk in resp.iter_bytes():
                total += len(chunk)
                if total > MAX_PDF_BYTES:
                    raise ValueError(f"远程 PDF 超过大小限制（{MAX_PDF_BYTES // (1024 * 1024)} MB）。")
                chunks.append(chunk)
            pdf_bytes = b"".join(chunks)

    inferred_name = posixpath.basename(unquote(parsed.path)) or "document.pdf"
    filename = validate_pdf_filename(remote_filename or inferred_name)
    result = client.upload_bytes(
        pdf_bytes,
        remote_folder=remote_folder,
        remote_filename=filename,
    )
    result["source_url"] = url
    return result


@mcp.tool()
def dpt_upload_pdf_base64(
    pdf_base64: str,
    remote_filename: str,
    remote_folder: str = ROOT_FOLDER,
) -> dict[str, Any]:
    """Upload a PDF provided as base64-encoded bytes to the DPT-RP1.

    Args:
        pdf_base64: Base64-encoded PDF file content.
        remote_filename: Filename on the device (e.g. 'notes.pdf').
        remote_folder: Target folder on the device (defaults to 'Document').
    """
    try:
        pdf_bytes = base64.b64decode(pdf_base64, validate=True)
    except Exception as exc:
        raise ValueError("pdf_base64 不是有效的 Base64 编码。") from exc
    if len(pdf_bytes) > MAX_PDF_BYTES:
        raise ValueError(f"PDF 超过大小限制（{MAX_PDF_BYTES // (1024 * 1024)} MB）。")
    return client.upload_bytes(
        pdf_bytes,
        remote_folder=remote_folder,
        remote_filename=validate_pdf_filename(remote_filename),
    )


@mcp.tool()
def dpt_download_pdf(
    remote_path: str,
    output_filename: str | None = None,
) -> dict[str, Any]:
    """Download a PDF (including handwritten annotations) from the DPT-RP1 into the downloads folder.

    Args:
        remote_path: Remote PDF path on the device (e.g. 'Document/Inbox/paper.pdf').
        output_filename: Optional filename inside the downloads folder.
    """
    norm_remote = normalize_remote_path(remote_path)
    filename = validate_pdf_filename(output_filename or posixpath.basename(norm_remote))
    DOWNLOADS_DIR.mkdir(parents=True, exist_ok=True)
    dest = (DOWNLOADS_DIR / filename).resolve()
    dest.relative_to(DOWNLOADS_DIR)

    pdf_bytes = client.download_bytes(norm_remote)
    dest.write_bytes(pdf_bytes)
    result: dict[str, Any] = {
        "downloaded": True,
        "remote_path": norm_remote,
        "container_path": str(dest),
        "size_bytes": len(pdf_bytes),
    }
    host_path = _host_download_path(dest)
    if host_path:
        result["host_path"] = host_path
    return result


@mcp.tool()
def dpt_create_folder(remote_path: str) -> dict[str, Any]:
    """Create a folder on the DPT-RP1 under Document/.

    Args:
        remote_path: Target folder path (e.g. 'Document/Papers/2026' or 'Papers/2026').
    """
    return client.create_folder(remote_path)


@mcp.tool()
def dpt_rename_folder(remote_path: str, new_name: str) -> dict[str, Any]:
    """Rename an existing folder on the DPT-RP1 within the same parent folder.

    Args:
        remote_path: Existing folder path (e.g. 'Document/OldName').
        new_name: New folder name (basename only, no slashes).
    """
    return client.rename_folder(remote_path, new_name)


@mcp.tool()
def dpt_delete_document(remote_path: str, confirm: bool = False) -> dict[str, Any]:
    """Delete a PDF document on the DPT-RP1. Requires confirm=True after explicit user approval.

    Args:
        remote_path: Remote PDF path on the device.
        confirm: Must be True to execute deletion.
    """
    if not confirm:
        return {
            "deleted": False,
            "requires_confirmation": True,
            "remote_path": normalize_remote_path(remote_path),
            "message": "删除文档不可恢复（会丢失手写批注）。请先向用户确认，再以 confirm=True 调用。",
        }
    return client.delete_document(remote_path)


@mcp.tool()
def dpt_delete_folder(remote_path: str, confirm: bool = False) -> dict[str, Any]:
    """Delete a folder on the DPT-RP1. Requires confirm=True after explicit user approval.

    Args:
        remote_path: Remote folder path on the device.
        confirm: Must be True to execute deletion.
    """
    if not confirm:
        return {
            "deleted": False,
            "requires_confirmation": True,
            "remote_path": normalize_remote_path(remote_path),
            "message": "删除文件夹不可恢复。请先向用户确认，再以 confirm=True 调用。",
        }
    return client.delete_folder(remote_path)


def main() -> None:
    host = os.environ.get("MCP_HOST", "0.0.0.0")
    port = int(os.environ.get("MCP_PORT", "8765"))
    path = os.environ.get("MCP_PATH", "/mcp")
    transport = os.environ.get("MCP_TRANSPORT", "streamable-http")

    auth_token = os.environ.get("MCP_AUTH_TOKEN", "").strip()
    if auth_token:
        from starlette.middleware import Middleware
        from starlette.middleware.base import BaseHTTPMiddleware

        class BearerAuthMiddleware(BaseHTTPMiddleware):
            async def dispatch(self, request: Request, call_next):
                if request.url.path == "/health":
                    return await call_next(request)
                auth_header = request.headers.get("authorization", "")
                if auth_header != f"Bearer {auth_token}":
                    return JSONResponse({"error": "Unauthorized"}, status_code=401)
                return await call_next(request)

        mcp.run(
            transport=transport,
            host=host,
            port=port,
            path=path,
            middleware=[Middleware(BearerAuthMiddleware)],
        )
    else:
        mcp.run(
            transport=transport,
            host=host,
            port=port,
            path=path,
        )


if __name__ == "__main__":
    main()
