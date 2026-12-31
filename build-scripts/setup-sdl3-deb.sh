#!/bin/bash
set -xeo pipefail

export SDL3_VERSION=3.4.10
export SDL3_IMAGE_VERSION=3.4.4
export SDL3_TTF_VERSION=3.2.2
export SDL3_MIXER_VERSION=3.2.4

export DEBIAN_FRONTEND='noninteractive'
export DEB_BUILD_OPTIONS='nocheck nodoc'
export DEB_BUILD_PROFILES='noinsttest nodoc'

sudo --shell <<-EOF
    apt-get update && \
    apt-get install \
        --quiet --assume-yes --no-install-recommends --no-upgrade \
		debhelper \
		devscripts \
		build-essential \
		ninja-build \
		glslang-tools
EOF

# Packages already on GHA ubuntu-24.04
[[ -n "$ACT" ]] && sudo apt-get install \
	dpkg-dev \
	fakeroot \
	rsync \
	git
# xxd 

# Prepare signature validation, use latest keyrings
mkdir --parents --mode=700 ~/.gnupg
sudo rsync --no-perms --recursive --compress \
    keyring.debian.org::keyrings/keyrings/ /usr/share/keyrings/
wget https://launchpad.net/ubuntu/+archive/primary/+files/debian-tag2upload-keyring_1.3_all.deb
sudo --shell <<-EOF
    apt-get install ./debian-tag2upload-keyring_1.3_all.deb
    gpg --no-default-keyring \
        --keyring /usr/share/keyrings/debian-tag2upload.gpg \
        --import  /usr/share/keyrings/debian-tag2upload.pgp
EOF

DSCVERIFY_KEYRINGS=$(
    find /usr/share/keyrings -maxdepth 1 -type f \
    \( -name '*.gpg' -o -name '*.pgp' \) -print |
    paste --serial --delimiter=:
)
touch "$HOME/.devscripts"
sed -i '/^[[:space:]]*DSCVERIFY_KEYRINGS[[:space:]]*=/d' "$HOME/.devscripts"
printf 'DSCVERIFY_KEYRINGS="%s"\n' "$DSCVERIFY_KEYRINGS" >> "$HOME/.devscripts"

echo "::debug::Download .dsc files"
U=https://launchpad.net/ubuntu/+archive/primary/+sourcefiles

build_dep() {
    local source_dir="$1"
    local dsc_file="$2"
    local source_url="$U/$3"

    [[ -d "$source_dir" ]] && return 0

    dget --quiet --download-only "$source_url"
    dscverify "$dsc_file"
    dpkg-source --extract "$dsc_file"
	# --no-check

    # Download build dependencies
    (cd "$source_dir" && sudo apt-get build-dep -y .)
}

build_dep \
    "libsdl3-${SDL3_VERSION}+ds" \
    "libsdl3_${SDL3_VERSION}+ds-1.dsc" \
    "libsdl3/${SDL3_VERSION}+ds-1/libsdl3_${SDL3_VERSION}+ds-1.dsc"

pushd "libsdl3-${SDL3_VERSION}+ds"
patch -p1 "$SDL3_PATCH"
# The pachtes require more dependencies
sudo apt-get install dh-sequence-dlopenlibdeps cmake fcitx-libs-dev libasound2-dev libdbus-1-dev libdecor-0-dev>=0.2.0 libdrm-dev libegl-dev libfribidi-dev libgbm-dev libgl-dev libgles-dev libibus-1.0-dev libopengl-dev libpipewire-0.3-dev>=0.3.44 libpulse-dev libsndio-dev libthai-dev libudev-dev liburing-dev libvulkan-dev libwayland-dev libx11-dev libxcursor-dev libxext-dev libxfixes-dev libxi-dev libxinerama-dev libxkbcommon-dev libxrandr-dev libxss-dev libxt-dev libxtst-dev libxv-dev libxxf86vm-dev wayland-protocols
dpkg-buildpackage -us -uc -b -Pnoinsttest,nodoc
popd
exit 0
sudo apt install \
	--quiet --assume-yes --no-install-recommends --no-upgrade \
	./libsdl3-0_${SDL3_VERSION}+ds-1_amd64.deb \
	./libsdl3-dev_${SDL3_VERSION}+ds-1_amd64.deb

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
cat >> debian/rules <<'EOF'

confflags += \
	-DBUILD_TESTING=OFF \
	-DSDL_TESTS=OFF \
	-DSDLIMAGE_VENDORED=OFF \
	-DSDLIMAGE_DEPS_SHARED=OFF \
	-DSDLIMAGE_STRICT=ON \
	-DSDLIMAGE_PNG=ON \
	-DSDLIMAGE_PNG_LIBPNG=ON \
	-DSDLIMAGE_JPG=ON \
	-DSDLIMAGE_AVIF=OFF \
	-DSDLIMAGE_JXL=OFF \
	-DSDLIMAGE_TIF=OFF \
	-DSDLIMAGE_WEBP=OFF \
	-DBUILD_SHARED_LIBS=ON \
	$(NULL)
EOF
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
	--quiet --assume-yes --no-install-recommends --no-upgrade \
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
