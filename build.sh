#!/usr/bin/env bash

VER="${EDUKE32_VER:-1ca05156a456ee0a60a6a0cb1c73c814369bea8c}" # a tag, branch or commit
URL="https://voidpoint.io/terminx/eduke32.git"

# The game data: the shareware's (version 1.3D)
SHAREWARE="https://dukeworld.duke4.net/classic%20dukeworld/share/3dduke13.zip"
SHAREWARE_SHA256="c67efd179022bc6d9bde54f404c707cbcbdc15423c20be72e277bc2bdddf3d0e"

SCRIPT_PATH="$(realpath "${BASH_SOURCE[0]}")"
SCRIPT_DIR="$(dirname "${SCRIPT_PATH}")"

TITLE="EDuke32"
TITLE_ID="EDUK00001"
CONTENT_ID="IV0000-${TITLE_ID}_00-EDUKE32000000000"
# PS4: 0x2 | 0x10000 (7 CPU mode) | 0x800000 (PS4 Pro mode)
ATTRIBUTE=8454146
# The download data, /download0 (MiB): the config, the savegames, Mesa's shader
# cache and the texture cache, which takes hundreds of MiB with the High
# Resolution Pack
DOWNLOAD_DATA_SIZE=1024
ASSETDIR="${SCRIPT_DIR}/sce_sys"

# The console: the first argument, ps4 or ps5
CONSOLE="${1:-ps4}"
case "${CONSOLE}" in
    ps4)
        TOOLCHAIN="orbis.sh"
        ;;
    ps5)
        TOOLCHAIN="prospero.sh"
        ;;
    *)
        echo "usage: $0 [ps4|ps5]"
        exit 1
        ;;
esac

if [[ -z "${LIBRE_SCE_SDK}" ]]; then
    echo "error: LIBRE_SCE_SDK is not set"
    exit 1
fi

for CMD in git make wget sha256sum unzip; do
    if ! command -v "${CMD}" >/dev/null; then
        echo "error: ${CMD} is not installed"
        exit 1
    fi
done

source "${LIBRE_SCE_SDK}/toolchain/${TOOLCHAIN}" || exit 1

if ! "${PKG_CONFIG}" --exists sdl2 egl flac vpx; then
    echo "error: SDL2, Mesa, FLAC and libvpx are not installed in the SDK (packages-sdk's packages)"
    exit 1
fi

TEMPDIR=$(mktemp -d)
trap 'rm -rf -- "$TEMPDIR"' EXIT
trap 'exit 130' INT
trap 'exit 143' TERM HUP

SRCDIR="${TEMPDIR}/eduke32"
APP0="${TEMPDIR}/app0"
NPROC="$(getconf _NPROCESSORS_ONLN)"

# With all commits, as EDuke32's version is the number of them
git clone -q --filter=blob:none --no-checkout "${URL}" "${SRCDIR}" || exit 1
cd "${SRCDIR}" || exit 1
git checkout -q --detach "${VER}" || exit 1

# The SDK's compiler has only one linker, and does not take the option
sed -i 's/-fuse-ld=lld//' Common.mak || exit 1

# What starts the game, and the functions that take paths, see sce_path.c
WRAP="-Wl"
for FUNC in open fopen opendir stat access mkdir unlink chdir getcwd; do
    WRAP+=",--wrap=${FUNC}"
done
"${CXX}" -O2 -Wall -Wextra -c "${SCRIPT_DIR}/sce_main.cpp" -o "${TEMPDIR}/sce_main.o" || exit 1
"${CC}" -O2 -Wall -Wextra -c "${SCRIPT_DIR}/sce_path.c" -o "${TEMPDIR}/sce_path.o" || exit 1

# SDL2main has main(), which calls the SDL_main() of sce_main.c, which calls
# EDuke32's own
SDL_CFLAGS="$("${PKG_CONFIG}" --cflags sdl2)" || exit 1
SDL_LIBS="$("${PKG_CONFIG}" --libs sdl2)" || exit 1

"${MAKE}" -j "${NPROC}" eduke32 \
          PLATFORM=BSD \
          PRETTY_OUTPUT=0 \
          HAVE_GTK2=0 \
          STARTUP_WINDOW=0 \
          USE_MIMALLOC=0 \
          LTO=0 \
          SDL_STATIC=0 \
          SDLCONFIG= \
          VC_BRANCH=master \
          CC="${CC}" \
          CXX="${CXX}" \
          AR="${AR}" \
          RANLIB="${RANLIB}" \
          STRIP= \
          CFLAGS="-I${SCRIPT_DIR}/include ${SDL_CFLAGS} -Dmain=eduke32_main" \
          LDFLAGS="${WRAP} ${TEMPDIR}/sce_main.o ${TEMPDIR}/sce_path.o ${SDL_LIBS} -lSceAppContent" || exit 1

mkdir -p "${APP0}/shareware" "${APP0}/sce_module" "${APP0}/sce_sys" || exit 1
"${ELF2SELF}" "${SRCDIR}/eduke32" "${APP0}/eboot.bin" || exit 1
cp "${SCRIPT_DIR}/eduke32.cfg" "${SRCDIR}/package/common/gpl-2.0.txt" \
   "${SRCDIR}/package/common/buildlic.txt" "${APP0}/" || exit 1

# Mesa: OpenGL, which is zink on RADV's Vulkan
MESA_VER="$("${PKG_CONFIG}" --modversion egl)" || exit 1
MODULES=(libEGL.so.1 libGL.so.1 "libgallium-${MESA_VER}.so" libvulkan.so.1)
for MODULE in "${MODULES[@]}"; do
    "${ELF2SELF}" "${SYSROOT}/user/local/lib/${MODULE}" "${APP0}/sce_module/${MODULE}" || exit 1
done

# The game data: the shareware's. (The full game is add-on content, see
# build-fullgame.sh.) The .SHR file is a zip archive too.
wget -O "${TEMPDIR}/shareware.zip" "${SHAREWARE}" || exit 1
if ! echo "${SHAREWARE_SHA256}  ${TEMPDIR}/shareware.zip" | sha256sum -c --quiet; then
    echo "error: ${SHAREWARE} is not the Duke Nukem 3D shareware"
    exit 1
fi
unzip -q -d "${TEMPDIR}" "${TEMPDIR}/shareware.zip" DN3DSW13.SHR || exit 1
unzip -qCLL -d "${APP0}/shareware" "${TEMPDIR}/DN3DSW13.SHR" \
      DUKE3D.GRP DUKE.RTS LICENSE.TXT || exit 1

# The package's images, and its param.sfo (PS4) or param.json (PS5)
cp "${ASSETDIR}/icon0.png" "${ASSETDIR}/pic0.png" "${ASSETDIR}/pic1.png" \
   "${APP0}/sce_sys/" || exit 1

cd "${APP0}" || exit 1
if [[ "${CONSOLE}" == "ps4" ]]; then
    "${MKPARAM}" -i APP_TYPE=1 \
                 -i ATTRIBUTE="${ATTRIBUTE}" \
                 -i SYSTEM_VER=0 \
                 -i DOWNLOAD_DATA_SIZE="${DOWNLOAD_DATA_SIZE}" \
                 -s4 CATEGORY=gd \
                 -s128 TITLE="${TITLE}" \
                 -s12 TITLE_ID="${TITLE_ID}" \
                 -s48 CONTENT_ID="${CONTENT_ID}" \
                 -s8 APP_VER=01.00 \
                 -s8 VERSION=01.00 \
                 "${APP0}/sce_sys/param.sfo" || exit 1
    "${MKGP4}" -c "${CONTENT_ID}" -o eduke32.gp4 . || exit 1
    "${MKPKG}" -o "${SCRIPT_DIR}/eduke32-ps4.pkg" eduke32.gp4 || exit 1
else
    # The PS5 only shows these pictures as DDS
    for PIC in pic0 pic1; do
        "${MKDDS}" "${ASSETDIR}/${PIC}.png" "${APP0}/sce_sys/${PIC}.dds" || exit 1
    done
    "${MKPARAM}" -i applicationCategoryType=0 \
                 -s applicationDrmType=standard \
                 -s contentId="${CONTENT_ID}" \
                 -s contentVersion=01.000.000 \
                 -i downloadDataSize="${DOWNLOAD_DATA_SIZE}" \
                 -s localizedParameters.defaultLanguage=en-US \
                 -s localizedParameters.en-US.titleName="${TITLE}" \
                 -s masterVersion=01.00 \
                 -s requiredSystemSoftwareVersion=0x0100000000000000 \
                 -s titleId="${TITLE_ID}" \
                 "${APP0}/sce_sys/param.json" || exit 1
    "${MKGP5}" -c "${CONTENT_ID}" -o eduke32.gp5 . || exit 1
    "${MKPKG}" -o "${SCRIPT_DIR}/eduke32-ps5.pkg" eduke32.gp5 || exit 1
fi
