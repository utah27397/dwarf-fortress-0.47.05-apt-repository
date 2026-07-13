# Dwarf Fortress 0.47.05 APT Repository

Static APT repository for the Debian packages published by these projects:

- [Dwarf Fortress 0.47.05 packaging](https://github.com/utah27397/dwarf-fortress-0.47.05-linux-x86_64-packaging)
- [DFHack 0.47.05-r8 packaging](https://github.com/utah27397/dfhack-0.47.05r8-linux-x86_64-packaging)
- [DFHack scripts backport packaging](https://github.com/utah27397/dfhack-scripts-backport-0.47.05r8-linux-packaging)
- [Dwarf Therapist v41.2.5 packaging](https://github.com/utah27397/dwarf-therapist-v41.2.5-linux-x86_64-packaging)

The GitHub Pages workflow downloads each project's latest release, verifies its
package name, architecture, and internal dependency constraints, builds standard
`pool/` and `dists/` trees, and publishes them. It runs after relevant changes,
on demand, and daily so new package releases are picked up automatically. If an
input contains multiple builds of a package, the newest one according to Debian
version ordering is published. Every selected package must also have a committed
detached signature that verifies against `keys/df04705-signing-public.asc`.
Unsigned or changed release assets cause the publication build to fail.

## Install

Install the published deb822 source definition:

```sh
curl -fsSL https://utah27397.github.io/dwarf-fortress-0.47.05-apt-repository/df04705-packaging.sources \
  -o /tmp/df04705-packaging.sources
sudo install -o root -g root -m 0644 /tmp/df04705-packaging.sources \
  /etc/apt/sources.list.d/df04705-packaging.sources
rm /tmp/df04705-packaging.sources
```

Update APT and install the package set:

```sh
sudo apt update
sudo apt install dwarf-fortress-0.47.05 dfhack-0.47.05+r8 \
  dfhack-scripts-backport-0.47.05+r8 dwarf-therapist-v41.2.5
```

The source currently uses `Trusted: yes` because the repository `Release`
metadata is not signed. The packages have independently verifiable detached
signatures, but APT does not enforce those signatures during installation.

Detached package signatures and the public key are published with the APT
repository. Verify a downloaded package independently with:

```sh
curl -LO https://utah27397.github.io/dwarf-fortress-0.47.05-apt-repository/df04705-signing-public.asc
curl -LO "https://utah27397.github.io/dwarf-fortress-0.47.05-apt-repository/pool/main/${package}.deb.asc"
gpg --import df04705-signing-public.asc
gpg --verify "${package}.deb.asc" "${package}.deb"
```

## Build Locally

The build requires `apt-ftparchive`, `dpkg-scanpackages`, `gzip`, and `xz`.
Fetching releases also requires the GitHub CLI.

```sh
make fetch
make check
```

To build from packages already present in the parent workspace:

```sh
make check PACKAGE_DIR=..
```

The generated repository is written to `public/`. Set `APT_SIGNING_KEY_ID` to a
GnuPG secret-key fingerprint to also produce `InRelease` and `Release.gpg`.

## Restore a Signing Key

Import an armored private-key backup into the dedicated local signing keyring:

```sh
./scripts/import-signing-key-backup.sh ~/df04705-signing-private.asc
```

The default keyring is `~/.local/share/df04705-apt-signing`. To restore into a
different keyring, pass its path as the second argument. The backup remains in
its original location and must be retained in encrypted offline storage.

## Signing and Pages

Create a dedicated signing key, export its public key for users, and store its
ASCII-armored secret key in the `APT_SIGNING_KEY` GitHub Actions secret. The
workflow imports that key only in the ephemeral Actions runner.

Configure GitHub Pages to use **GitHub Actions** as its source. The workflow can
then be started manually, and its daily schedule will keep the repository in
sync with the four latest releases.
