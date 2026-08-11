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


cli.commands["delete"] = delete_document_by_listing
cli.commands["delete-folder"] = delete_folder_by_listing


if __name__ == "__main__":
    raise SystemExit(cli.main())
