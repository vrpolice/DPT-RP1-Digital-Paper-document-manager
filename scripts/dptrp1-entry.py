import os
import unicodedata

from dptrp1.cli import dptrp1 as cli


def _entry_by_path(device, remote_path, entry_type):
    path = cli.add_prefix(remote_path)
    entries = [entry for entry in device.list_all() if entry.get("entry_type") == entry_type]
    exact = [entry for entry in entries if entry.get("entry_path") == path]
    if len(exact) == 1:
        return exact[0]

    # macOS and the device can represent accented or compatibility characters
    # differently. Only use a Unicode-normalized match when it is unambiguous.
    normalized = unicodedata.normalize("NFC", path)
    matches = [
        entry for entry in entries
        if unicodedata.normalize("NFC", entry.get("entry_path", "")) == normalized
    ]
    if len(matches) == 1:
        return matches[0]
    if len(matches) > 1:
        raise RuntimeError("Multiple device entries match this path; no item was deleted.")
    raise RuntimeError("The selected item could not be found on the device; no item was deleted.")


def delete_document_by_listing(device, remote_path):
    entry = _entry_by_path(device, remote_path, "document")
    device.delete_document_by_id(entry["entry_id"])


def delete_folder_by_listing(device, remote_path):
    entry = _entry_by_path(device, remote_path, "folder")
    device.delete_folder_by_id(entry["entry_id"])


def rename_folder_by_listing(device, old_path, new_path):
    old_path = cli.add_prefix(old_path)
    new_path = cli.add_prefix(new_path)
    if old_path == cli.ROOT_FOLDER:
        raise RuntimeError("The root folder cannot be renamed.")
    if os.path.dirname(old_path) != os.path.dirname(new_path):
        raise RuntimeError("Folder rename cannot move an item to another parent.")
    folder = _entry_by_path(device, old_path, "folder")
    parent_path = os.path.dirname(old_path)
    parent = (
        device._resolve_object_by_path(parent_path)
        if parent_path == cli.ROOT_FOLDER
        else _entry_by_path(device, parent_path, "folder")
    )
    device._put_endpoint(
        f'/folders/{folder["entry_id"]}',
        data={"folder_name": os.path.basename(new_path), "parent_folder_id": parent["entry_id"]},
    )


cli.commands["delete"] = delete_document_by_listing
cli.commands["delete-folder"] = delete_folder_by_listing
cli.commands["rename-folder"] = rename_folder_by_listing


if __name__ == "__main__":
    raise SystemExit(cli.main())
