#!/bin/sh
# Builds the packages in containers, so the only host requirement is Podman.
#   packaging/podman-build.sh [deb|rpm|flatpak|all]   (default: all)
# Output goes where the plain scripts put it: the .deb and .flatpak in the top
# of the tree, the .rpm under build-rpm/rpmbuild/RPMS/.
set -eu

root=$(cd "$(dirname "$0")/.." && pwd)
targets=${*:-all}
[ "$targets" = all ] && targets="deb rpm flatpak"

run() {
	podman run --rm --pull=newer -v "$root:/src:z" -w /src "$@"
}

for target in $targets; do
	case $target in
	deb)
		run docker.io/library/debian:trixie sh -euc '
			apt-get update
			DEBIAN_FRONTEND=noninteractive apt-get install -y --no-install-recommends \
				meson ninja-build gcc libc6-dev pkgconf \
				libgtk-4-dev libadwaita-1-dev libbluetooth-dev
			./packaging/build-deb.sh'
		;;
	rpm)
		run registry.fedoraproject.org/fedora:latest sh -euc '
			dnf -y install rpm-build meson gcc pkgconf-pkg-config \
				gtk4-devel libadwaita-devel bluez-libs-devel
			./packaging/build-rpm.sh'
		;;
	flatpak)
		# flatpak-builder sandboxes each build step with bubblewrap, which
		# needs --privileged inside a container. The runtimes (about 1 GB)
		# are kept in a named volume so later builds skip the download.
		runtime=$(sed -n "s/^runtime-version: '\(.*\)'/\1/p" \
			"$root/packaging/flatpak/io.github.momentum_anc.yaml")
		run --privileged \
			-v momentum-anc-flatpak:/root/.local/share/flatpak \
			-e RUNTIME="$runtime" registry.fedoraproject.org/fedora:latest sh -euc '
			dnf -y install flatpak flatpak-builder git
			flatpak remote-add --user --if-not-exists flathub \
				https://dl.flathub.org/repo/flathub.flatpakrepo
			flatpak install --user -y --noninteractive flathub \
				org.gnome.Platform//$RUNTIME org.gnome.Sdk//$RUNTIME
			./packaging/build-flatpak.sh'
		;;
	*)
		echo "unknown target: $target (want deb, rpm, flatpak or all)" >&2
		exit 2
		;;
	esac
done