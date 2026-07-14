# Dwarf Fortress 0.47.05 APT Repository

Signed APT repository for these Debian packages:

- [Dwarf Fortress 0.47.05 packaging](https://github.com/utah27397/dwarf-fortress-0.47.05-linux-x86_64-packaging)
- [DFHack 0.47.05-r8 packaging](https://github.com/utah27397/dfhack-0.47.05r8-linux-x86_64-packaging)
- [Custom DFHack 0.47.05-r8 packaging](https://github.com/utah27397/dfhack-custom-0.47.05r8-linux-x86_64-packaging)
- [DFHack scripts backport packaging](https://github.com/utah27397/dfhack-scripts-backport-0.47.05r8-linux-packaging)
- [Dwarf Therapist v41.2.5 packaging](https://github.com/utah27397/dwarf-therapist-v41.2.5-linux-x86_64-packaging)

## Install

Add the repository and install the package set:

```sh
curl -fsSL https://utah27397.github.io/dwarf-fortress-0.47.05-apt-repository/df04705-packaging.sources \
  | sudo tee /etc/apt/sources.list.d/df04705-packaging.sources > /dev/null
sudo apt update
sudo apt install dwarf-fortress-0.47.05 dfhack-custom-0.47.05+r8 \
  dfhack-scripts-backport-0.47.05+r8 dwarf-therapist-v41.2.5
```

The custom DFHack package replaces `dfhack-0.47.05+r8`; the two packages
intentionally cannot be installed together. The scripts backport works with
either package.

The downloaded `.sources` file is plain-text deb822 configuration. It contains
the repository URL, suite, component, supported architecture, and embedded
public key; it does not execute code or install software. APT uses the embedded
key to verify the signed `InRelease` metadata and every indexed package checksum.

## Remove

```sh
sudo rm /etc/apt/sources.list.d/df04705-packaging.sources
sudo apt update
```
