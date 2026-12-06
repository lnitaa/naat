# less for offline NAAT documentation

The Linux amd64 and arm64 executables are built from Debian's Bookworm security source `less_590-2.1~deb12u2`. Both have musl and ncurses linked statically so they can use the terminal on a server with a different system library ABI. The upstream source and Debian packaging patches are in `src/`. `LICENSE` includes notices for the linked libraries. [Debian security archive](https://deb.debian.org/debian-security/pool/updates/main/l/less/)

The two source archives and Debian binary packages used for their copyright notices were verified against the Bookworm security indexes and signed InRelease metadata. The static ncurses libraries and headers are from the Alpine 3.22 main repository, version `6.5_p20250503-r0`. The signed Alpine indexes, package checksums and package payload hashes were verified for each architecture. `UPSTREAM_SHA256SUMS` records the input archive digests. [Debian signing keys](https://ftp-master.debian.org/keys.html) · [Alpine package](https://pkgs.alpinelinux.org/package/v3.22/main/x86_64/ncurses-static)

## Build details

1. Extract the less source and Debian packaging. Apply the patches in `debian/patches/series` in order with `patch -p1`.
2. Extract the target headers from the Alpine `ncurses-dev` package and `libncursesw.a` from `ncurses-static`. Use `zig cc -target x86_64-linux-musl` or `zig cc -target aarch64-linux-musl` as `CC`. The compiler used for the bundled builds was Zig 0.14.1. [Compiler release](https://ziglang.org/download/0.14.1/)
3. Run `./configure --build=x86_64-linux-gnu --host=ARCH-linux-musl --with-regex=posix`, replacing `ARCH` with the target CPU. Set `CFLAGS` to `-Os -std=gnu89` with the extracted header include path, and `LDFLAGS` to `-static` with the extracted library search path.
4. Compile the source objects listed for the `less` target using the generated `defines.h`, `-I.`, `-Dwinch=less_winch`, `-DBINDIR='"/usr/bin"'` and `-DSYSDIR='"/etc"'`. Renaming the less signal handler avoids a collision with the ncurses window API. Link with `-static -s` and the target's `libncursesw.a`. Verify the ELF CPU and absence of both `PT_INTERP` and `PT_DYNAMIC` before updating the manifest.

To verify the bundled executables, license and source archives, run `sha256sum -c SHA256SUMS` from this directory.
