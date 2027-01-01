# Smart Unzip

Local ZIP extraction for macOS 15+. A menu bar app built with Swift 6, AppKit and the system libarchive.

## Run

Install Xcode Command Line Tools and run `bash build.sh`, then open `build/SmartUnzip.app`. Select one or more ZIP files. The app creates a new folder beside each archive, appending a number if needed. Use the archive icon to process another batch.

The default action keeps the source archives. The final dialog can reveal results in Finder or move successfully extracted originals to Trash. Failed archives stay in place. Nothing is uploaded.

## Limits

For ordinary files and folders only. No symlinks, traversal, encrypted ZIPs, resource fork reconstruction or executable permissions. Rejects empty archives, paths over 80 components, more than 20,000 entries or over 4 GiB of extracted data per ZIP. Each archive is unpacked into private staging before a non-replacing rename. Quarantine is copied to extracted files when present.

## Test

Run `python3 test.py` after building. Tests use temporary files. The executable also supports `--extract /path/to/file.zip` without any Trash action.

Builds are locally signed. To use a development certificate set SIGN_IDENTITY to its name before building.
