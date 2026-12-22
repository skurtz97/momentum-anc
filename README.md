# Momentum ANC

A small GTK 4 / libadwaita app for controlling a Sennheiser **MOMENTUM 4** from Linux:
noise cancellation, transparency, adaptive mode, bass boost, a five-band equalizer,
battery level, and the firmware version. It talks to the headset directly over
Bluetooth (GAIA v3 over RFCOMM), so it needs no account, no phone, and no network.

The full protocol notes — frame format, every command id, captures from real
hardware — are in [`docs/protocol.md`](docs/protocol.md).

<img width="484" height="921" alt="image" src="https://github.com/user-attachments/assets/dc4fd4d3-88fc-4edc-a0ec-554065f55443" />


## Features

| control | status |
|---|---|
| Active noise cancellation | on/off |
| Transparency | on/off (the MOMENTUM 4 has no adjustable level) |
| Adaptive noise cancellation | follows the noise around you |
| Bass boost | on/off |
| Equalizer | five bands, ±6 dB in 0.5 dB steps (the headset stores ±6 dB as −60…60) |
| Battery | read as a percentage |
| Firmware | shown in the *Device* group |
| Reconnect | automatic; header button to force it |

All of it is verified against a real MOMENTUM 4 (`M4AEBT PRIDE`, firmware 3.38.3).
Every change is written to the headset and read back, so each switch shows what the
device actually accepted.

Not implemented yet: sidetone, smart pause, on-head detection, sound profile, and
device-initiated notifications (see [Limitations](#limitations)).

## Requirements

* Linux with BlueZ, and the headset paired (Bluetooth Classic / SPP)
* GTK 4 ≥ 4.16 and libadwaita ≥ 1.6 at runtime
* To build: [Meson](https://mesonbuild.com) ≥ 1.5, Ninja, a C compiler, and the
  development packages:
  * Fedora: `meson gcc gtk4-devel libadwaita-devel bluez-libs-devel`
  * Debian/Ubuntu: `meson ninja-build build-essential libgtk-4-dev libadwaita-1-dev libbluetooth-dev`
  * Arch: `meson gcc gtk4 libadwaita bluez-libs`

## Install

Packages are built from this tree (see [Packaging](#packaging)); there are no hosted
downloads yet.

```sh
# Fedora / openSUSE, from the finished .rpm
sudo dnf install ./momentum-anc-1.0.0-1.fc45.x86_64.rpm

# Debian / Ubuntu
sudo apt install ./momentum-anc_1.0.0_amd64.deb

# Flatpak, any distribution
flatpak install --user ./momentum-anc-1.0.0.flatpak
```

### From source

```sh
meson setup build
meson compile -C build
meson test -C build        # codec tests, no headset needed
sudo meson install -C build
```

For a local, uninstalled run: `./build/src/momentum-anc`.

## Testing

`meson test` runs the GAIA codec tests and a headless UI test that builds the window
without a device, so it covers the paths that used to crash on a missing session. Both
run again under valgrind memcheck, which fails on any invalid access or definite leak:

```sh
meson test -C build                    # codec + UI, then both under valgrind
meson test -C build --suite valgrind   # only the memcheck runs
```

The UI test needs a display for GTK; without `xvfb-run` it is skipped, and the valgrind
runs are skipped when valgrind is not installed.

For ASan and UBSan:

```sh
meson setup build-asan -Db_sanitize=address,undefined --buildtype=debug
meson test -C build-asan --no-suite valgrind
```

Memcheck and ASan do not mix, hence dropping the valgrind suite there.

## Usage

```sh
momentum-anc                      # first paired device whose alias starts with "MOMENTUM"
momentum-anc --device 80:C3:BA:66:BE:5C
```

The header bar shows the connection state and the rows are disabled while
disconnected. The app keeps looking for the headset on a worker thread, so it can be
started before the headphones are switched on, and it reconnects by itself after the
headset goes out of range; the refresh button only forces an immediate retry. There is
no device picker on purpose: the RFCOMM control channel is not advertised in the
Bluetooth service list, so discovery matches on the BlueZ alias instead of a UUID.

## Packaging

All three packages install the same four files — the binary, a `.desktop` entry, an
AppStream metainfo file, and a scalable icon — and take their version from
`meson.build`.

### In containers (recommended)

With only [Podman](https://podman.io) on the host, build any or all of them in a
container:

```sh
./packaging/podman-build.sh            # deb, rpm and flatpak
./packaging/podman-build.sh deb        # Debian trixie   -> momentum-anc_1.0.0_amd64.deb
./packaging/podman-build.sh rpm        # Fedora latest   -> build-rpm/rpmbuild/RPMS/x86_64/*.rpm
./packaging/podman-build.sh flatpak    # Fedora + flatpak-builder -> momentum-anc-1.0.0.flatpak
```

Each target mounts the tree into a fresh container, installs the build dependencies
there, and runs the matching `packaging/build-*.sh` script below. The flatpak
container runs `--privileged` because `flatpak-builder` sandboxes each build step
with bubblewrap. It keeps the GNOME runtime (about 1 GB) in the Podman volume
`momentum-anc-flatpak`, so only the first build downloads it; remove it with
`podman volume rm momentum-anc-flatpak`.

The scripts can also run directly on a host that has the build dependencies.

### Deb

```sh
./packaging/build-deb.sh          # -> momentum-anc_1.0.0_amd64.deb
```

The script runs `meson install` into a staging directory, writes the control file
(`Depends: libgtk-4-1 (>= 4.16), libadwaita-1-0 (>= 1.6), libbluetooth3`) and lets
`dpkg-deb` build the archive. Needs `dpkg-deb`, `meson`, `ninja`.

### RPM

```sh
./packaging/build-rpm.sh          # needs rpm-build on Fedora
```

The script tars the working tree, stamps the current version into
`packaging/momentum-anc.spec`, and runs `rpmbuild -bb`; `%check` runs `meson test`
during the build.

### Flatpak

```sh
./packaging/build-flatpak.sh            # -> momentum-anc-1.0.0.flatpak
./packaging/build-flatpak.sh --install  # and install it for the current user
```

The manifest, `packaging/flatpak/io.github.momentum_anc.yaml`, builds the tree against
`org.gnome.Platform//50`. The GNOME SDK already ships the BlueZ headers and
`libbluetooth`, so the app is the only module. The script uses the host
`flatpak-builder`, or the `org.flatpak.Builder` app from Flathub when there is none.
Either way it exports to a local repository and installs the bundle with the host
`flatpak`, so the exported launcher gets a working `Exec=/usr/bin/flatpak …` line and
needs no patching.

The sandbox permissions are:

* `--allow=bluetooth` and `--share=network` for the RFCOMM socket. The kernel only
  offers Bluetooth sockets in the host's network namespace, so without
  `--share=network` `socket(AF_BLUETOOTH, …)` fails with `EAFNOSUPPORT` even though
  Bluetooth is allowed. The app opens no network connections.
* `--system-talk-name=org.bluez` to find the paired headset.
* Wayland/X11, IPC and DRI for the window.

The Flatpak and the RPM or Deb use the same app id, so install only one of them. With
both installed, the Flatpak's launcher hides the native one.
## How it works

```text
src/gaia.[ch]     GAIA v3 frame codec and the command table (no I/O, unit tested)
src/bt.[ch]       RFCOMM transport (channel 15) and BlueZ device lookup
src/session.[ch]  worker thread: connect, blocking reads, decode, push to the UI
src/ui.[ch]       libadwaita window and rows
src/main.c        argument parsing, application startup
src/test-gaia.c   assert-based tests for build/parse/decode
data/             .desktop, AppStream metainfo and icon, installed by meson
packaging/        deb/rpm/flatpak build scripts, rpm spec, flatpak manifest,
                  podman wrapper
docs/protocol.md  the protocol notes
```

One `GThread` per session does the blocking RFCOMM I/O; results reach the main loop
through `g_idle_add`, and UI callbacks hand writes back to the worker under a mutex.
The UI never blocks on the socket.

## Limitations

* One headset at a time, and it must already be paired.
* GAIA sits on RFCOMM **channel 15** on the MOMENTUM 4; other Sennheiser models
  differ. Channel 14 is iAP2 — sending GAIA frames there powers the headset off.
* RFCOMM admits one client: the phone app and this app cannot control the headset at
  the same time.
* Values are read on connect only. Changes made from the phone are not reflected
  until the refresh button is pressed, because the app does not subscribe to
  device notifications.

## Roadmap

* Subscribe to device notifications (`0007` with feature ids) so the UI follows
  changes made from the phone.
* Device picker when several headsets are paired.
* Sidetone, smart pause, on-head detection, auto power-off.

## License

MIT — see [LICENSE](LICENSE).
