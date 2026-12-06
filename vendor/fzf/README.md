# Offline fzf for the optional NAAT interface

NAAT includes the official fzf 0.75.0 Linux executables for amd64 and arm64. The optional UI installer copies the build for the operator's machine. The base installer and remote servers do not require fzf. The upstream source at commit `c7bf2b8eea25952dd257a466c0afa72faae206fb` is in `src/fzf-0.75.0-source.tar.gz`. The MIT license accompanies the executables. [Official release](https://github.com/junegunn/fzf/releases/tag/v0.75.0) · [Pinned source](https://github.com/junegunn/fzf/tree/c7bf2b8eea25952dd257a466c0afa72faae206fb)

## Verify the copy in NAAT

Run the following in this directory on Linux. This reads the bundled artifacts without installing anything.

```bash
sha256sum --check SHA256SUMS
```

`UPSTREAM_SHA256SUMS` is the upstream release checksum list for the original archives. Its SHA-256 is `7ac865fdb2d656f32641b4cc3f5c3b75a5afaa20e4a1c3b704df7d71dd2e0470`. Each Linux release archive was verified before extracting its single `fzf` executable. `SHA256SUMS` records the extracted binaries, source archive and license. [Upstream checksums](https://github.com/junegunn/fzf/releases/download/v0.75.0/fzf_0.75.0_checksums.txt) · [Source archive](https://codeload.github.com/junegunn/fzf/tar.gz/c7bf2b8eea25952dd257a466c0afa72faae206fb)

## Updating the vendored release

1. Select an upstream release and resolve its tag to a full Git commit. Download the two published `linux_amd64.tar.gz` and `linux_arm64.tar.gz` artifacts and the checksum list from that release.
2. Compare the checksum list with the digest on the release API. Verify both archives against the list and extract `fzf` into the corresponding `linux-*` directory.
3. Fetch the source tarball by full commit. Copy its `LICENSE`, update `VERSION` and the links above, and regenerate `SHA256SUMS` for the two executables, source archive and license.
4. Exercise the new picker with the NAAT launcher in a disposable Linux environment. Future installations use this reviewed copy even if the upstream download becomes unavailable.
