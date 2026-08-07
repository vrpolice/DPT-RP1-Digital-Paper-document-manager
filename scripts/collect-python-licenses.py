import importlib.metadata
import pathlib
import shutil
import sys


destination = pathlib.Path(sys.argv[1])
destination.mkdir(parents=True, exist_ok=True)

for distribution in importlib.metadata.distributions():
    name = distribution.metadata.get("Name", "unknown").replace("/", "-")
    license_files = [
        pathlib.Path(distribution.locate_file(file))
        for file in (distribution.files or [])
        if pathlib.Path(file).name.lower().startswith(("license", "copying", "notice"))
    ]
    if not license_files:
        continue
    package_directory = destination / name
    package_directory.mkdir(exist_ok=True)
    for index, source in enumerate(license_files):
        if source.is_file():
            shutil.copy2(source, package_directory / f"{index:02d}-{source.name}")

python_executable = pathlib.Path(sys._base_executable).resolve()
python_license = next((parent / "LICENSE" for parent in python_executable.parents if (parent / "LICENSE").is_file()), None)
if python_license:
    shutil.copy2(python_license, destination / "PYTHON-LICENSE")
