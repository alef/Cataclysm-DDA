#!/bin/bash
set -eo pipefail

export SDL3_VERSION=3.4.10
export SDL3_IMAGE_VERSION=3.4.4
export SDL3_TTF_VERSION=3.2.2
export SDL3_MIXER_VERSION=3.2.4

export DEBIAN_FRONTEND='noninteractive'
export DEB_BUILD_OPTIONS='nocheck nodoc'
export DEB_BUILD_PROFILES='noinsttest nodoc'

# trap "sudo rm /etc/apt/apt.conf.d/99-cdda" EXIT
sudo tee /etc/apt/apt.conf.d/99-cdda <<-EOF
Quiet "true";
APT::Install-Recomends "false";
APT::Get::Show-Upgrade "false";
APT::Get::Upgrade "false";
APT::Get::Assume-Yes "true";
EOF

# My local proxy cache
[[ -n "$ACT" ]] && {
	sudo tee /etc/apt/sources.list.d/leaseweb.sources <<-EOF
		Types: deb
		URIs: http://mirror.de.leaseweb.net/ubuntu/
		Suites: noble
		Components: main
		Signed-By: /usr/share/keyrings/ubuntu-archive-keyring.gpg
EOF
		# Suites: noble noble-updates noble-backports
		# Components: main universe restricted multiverse
# 	sudo tee /etc/apt/apt.conf.d/01proxy <<-EOF
# 		Acquire::http::Proxy "http://172.24.43.50:3142";
# 		Acquire::https::Proxy "http://172.24.43.50:3142";
# EOF
	sudo apt update
	sudo apt-get install \
	dpkg-dev fakeroot rsync git
}

sudo apt-get update
sudo apt-get install \
	debhelper devscripts build-essential ninja-build glslang-tools xxd

# Prepare signature validation, use latest keyrings
old_keyring() {
	mkdir --parents --mode=700 ~/.gnupg
	sudo rsync --no-perms --recursive --compress \
		keyring.debian.org::keyrings/keyrings/ /usr/share/keyrings/
	wget https://launchpad.net/ubuntu/+archive/primary/+files/debian-tag2upload-keyring_1.3_all.deb
	sudo apt-get install ./debian-tag2upload-keyring_1.3_all.deb
	sudo gpg --no-default-keyring \
		--keyring /usr/share/keyrings/debian-tag2upload.gpg \
		--import  /usr/share/keyrings/debian-tag2upload.pgp

	DSCVERIFY_KEYRINGS=$(
		find /usr/share/keyrings -maxdepth 1 -type f \
		\( -name '*.gpg' -o -name '*.pgp' \) -print |
		paste --serial --delimiter=:
	)
}

old_keyring

# touch "$HOME/.devscripts"
# sed -i '/^[[:space:]]*DSCVERIFY_KEYRINGS[[:space:]]*=/d' "$HOME/.devscripts"
printf 'DSCVERIFY_KEYRINGS="%s"\n' "$DSCVERIFY_KEYRINGS" >"$HOME/.devscripts"

# Download package description and get the build dependencies
build_dep() {
    local source_dir="$1"
    local dsc_file="$2"
    local source_url="https://launchpad.net/ubuntu/+archive/primary/+sourcefiles/$3"
    [[ -d "$source_dir" ]] && return 0

    dget --quiet --download-only "$source_url"
    dscverify "$dsc_file"
    dpkg-source --extract "$dsc_file"

    (cd "$source_dir" && sudo apt-get build-dep -y .)
}

build_dep \
    "libsdl3-${SDL3_VERSION}+ds" \
    "libsdl3_${SDL3_VERSION}+ds-1.dsc" \
    "libsdl3/${SDL3_VERSION}+ds-1/libsdl3_${SDL3_VERSION}+ds-1.dsc"

# Use our CMake definitions
pushd "libsdl3-${SDL3_VERSION}+ds"
if patch --dry-run --batch --forward --strip=1 --input="$SDL3_PATCH"; then
	patch --batch --forward --strip=1 --input="$SDL3_PATCH"
fi	

# The patched libsdl3 build now requires more dependencies than the original dsc
sudo apt-get install \
	dh-sequence-dlopenlibdeps cmake fcitx-libs-dev libasound2-dev libdbus-1-dev libdecor-0-dev>=0.2.0 libdrm-dev libegl-dev libfribidi-dev libgbm-dev libgl-dev libgles-dev libibus-1.0-dev libopengl-dev libpipewire-0.3-dev>=0.3.44 libpulse-dev libsndio-dev libthai-dev libudev-dev liburing-dev libvulkan-dev libwayland-dev libx11-dev libxcursor-dev libxext-dev libxfixes-dev libxi-dev libxinerama-dev libxkbcommon-dev libxrandr-dev libxss-dev libxt-dev libxtst-dev libxv-dev libxxf86vm-dev wayland-protocols
dpkg-buildpackage -us -uc -b -Pnoinsttest,nodoc
popd

# Install libsdl3-dev now because following source packages require it
sudo apt install \
	./libsdl3-0_${SDL3_VERSION}+ds-1_amd64.deb \
	./libsdl3-dev_${SDL3_VERSION}+ds-1_amd64.deb

# Image, TTF and mixer
sudo apt-get install \
	fonts-noto-mono libharfbuzz-dev
build_dep \
    "libsdl3-image-${SDL3_IMAGE_VERSION}+ds" \
    "libsdl3-image_${SDL3_IMAGE_VERSION}+ds-2.dsc" \
    "libsdl3-image/${SDL3_IMAGE_VERSION}+ds-2/libsdl3-image_${SDL3_IMAGE_VERSION}+ds-2.dsc"
build_dep \
    "libsdl3-ttf-${SDL3_TTF_VERSION}+ds" \
    "libsdl3-ttf_${SDL3_TTF_VERSION}+ds-2.dsc" \
    "libsdl3-ttf/${SDL3_TTF_VERSION}+ds-2/libsdl3-ttf_${SDL3_TTF_VERSION}+ds-2.dsc"
build_dep \
    "libsdl3-mixer-${SDL3_MIXER_VERSION}+ds" \
    "libsdl3-mixer_${SDL3_MIXER_VERSION}+ds-1.dsc" \
    "libsdl3-mixer/${SDL3_MIXER_VERSION}+ds-1/libsdl3-mixer_${SDL3_MIXER_VERSION}+ds-1.dsc"

pushd "libsdl3-image-${SDL3_IMAGE_VERSION}+ds"
if patch --dry-run --batch --forward --strip=1 --input="$SDL3_IMAGE_PATCH"; then
	patch --batch --forward --strip=1 --input="$SDL3_IMAGE_PATCH"
fi
dpkg-buildpackage -us -uc -b -Pnoinsttest,nodoc
popd

pushd "libsdl3-ttf-${SDL3_TTF_VERSION}+ds"
cat >> debian/rules <<'EOF'

confflags += \
	-DBUILD_TESTING=OFF \
	-DSDL_TESTS=OFF \
	-DSDLTTF_VENDORED=OFF \
	-DSDLTTF_STRICT=ON \
	-DSDLTTF_PLUTOSVG=OFF \
	-DBUILD_SHARED_LIBS=ON \
	$(NULL)

execute_before_dh_auto_build:
	test -s examples/testgputext/shaders/shader.vert.spv.h
EOF
dpkg-buildpackage -us -uc -b -Pnoinsttest,nodoc
popd

sudo apt install \
	libwavpack-dev

pushd libsdl3-mixer-${SDL3_MIXER_VERSION}+ds
cat >> debian/rules <<'EOF'

confflags += \
	-DBUILD_TESTING=OFF \
	-DSDL_TESTS=OFF \
	-DSDLMIXER_VENDORED=OFF \
	-DSDLMIXER_DEPS_SHARED=OFF \
	-DSDLMIXER_STRICT=ON \
	-DSDLMIXER_FLAC=ON \
	-DSDLMIXER_FLAC_LIBFLAC=ON \
	-DSDLMIXER_FLAC_DRFLAC=OFF \
	-DSDLMIXER_MP3=ON \
	-DSDLMIXER_MP3_MPG123=ON \
	-DSDLMIXER_MP3_DRMP3=OFF \
	-DSDLMIXER_VORBIS_VORBISFILE=ON \
	-DSDLMIXER_VORBIS_STB=OFF \
	-DSDLMIXER_VORBIS_TREMOR=OFF \
	-DSDLMIXER_WAVPACK=ON \
	-DSDLMIXER_OPUS=OFF \
	-DSDLMIXER_MOD=OFF \
	-DSDLMIXER_MIDI=OFF \
	-DSDLMIXER_GME=OFF \
	-DBUILD_SHARED_LIBS=ON \
	$(NULL)
EOF
dpkg-buildpackage -us -uc -b -Pnoinsttest,nodoc
popd
