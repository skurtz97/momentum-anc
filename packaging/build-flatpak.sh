#!/bin/sh
# Builds a .flatpak bundle from the working tree and, with --install, installs
# it into the user installation. Needs flatpak, the org.gnome.Sdk and
# org.gnome.Platform runtimes named in the manifest, and either a host
# flatpak-builder or the org.flatpak.Builder app from Flathub.
set -eu

root=$(cd "$(dirname "$0")/.." && pwd)
cd "$root"

name=momentum-anc
app=io.github.momentum_anc
version=$(sed -n "s/^  version: '\(.*\)',/\1/p" meson.build)
manifest=packaging/flatpak/$app.yaml
top=$root/build-flatpak

install=false
case "${1:-}" in --install) install=true ;; esac

if command -v flatpak-builder >/dev/null 2>&1; then
	set -- flatpak-builder
else
	# The builder app only sees the system installation by default; point it
	# at the user one too, where the runtimes usually live.
	set -- flatpak run --user --command=flatpak-builder \
		--env=FLATPAK_SYSTEM_DIR="$HOME/.local/share/flatpak" \
		org.flatpak.Builder
fi

rm -rf "$top"
# Export into a repository instead of using --install: an install done by the
# builder app writes Exec=/app/bin/flatpak into the exported .desktop file and
# GNOME then hides the launcher. Installing with the host flatpak writes the
# right path.
"$@" --force-clean --disable-rofiles-fuse --state-dir="$top/state" \
	--repo="$top/repo" "$top/app" "$manifest"

out=$root/$name-$version.flatpak
flatpak build-bundle \
	--runtime-repo=https://dl.flathub.org/repo/flathub.flatpakrepo \
	"$top/repo" "$out" "$app"

if $install; then
	flatpak install --user --noninteractive --reinstall "$out"
fi
echo "$out"