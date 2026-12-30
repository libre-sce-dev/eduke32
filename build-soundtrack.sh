#!/usr/bin/env bash
# Makes the add-on content package of the SC-55 music pack, which is
# downloaded to data/, unless it is there already.

NAME="soundtrack"
TITLE="Duke Nukem 3D (SC-55 soundtrack)"
TITLE_ID="EDUK00001"
CONTENT_ID="IV0000-${TITLE_ID}_00-DUKE3DSOUNDTRACK"

URL="https://www.duke4.org/files/nightfright/music/duke3d_music-sc55.zip"
SHA256="e123574fb5629b4871338a83a4ecb882aa6c8f5993f2e90e08439e5faf139087"

SCRIPT_PATH="$(realpath "${BASH_SOURCE[0]}")"
SCRIPT_DIR="$(dirname "${SCRIPT_PATH}")"
ZIP="${SCRIPT_DIR}/data/$(basename "${URL}")"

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

for CMD in wget sha256sum unzip; do
    if ! command -v "${CMD}" >/dev/null; then
        echo "error: ${CMD} is not installed"
        exit 1
    fi
done

source "${LIBRE_SCE_SDK}/toolchain/${TOOLCHAIN}" || exit 1

TEMPDIR=$(mktemp -d)
trap 'rm -rf -- "$TEMPDIR"' EXIT
trap 'exit 130' INT
trap 'exit 143' TERM HUP

if [[ ! -f "${ZIP}" ]]; then
    mkdir -p "${SCRIPT_DIR}/data" || exit 1
    wget -O "${ZIP}.part" "${URL}" || exit 1
    mv "${ZIP}.part" "${ZIP}" || exit 1
fi
if ! echo "${SHA256}  ${ZIP}" | sha256sum -c --quiet; then
    echo "error: ${ZIP} is not the expected file, delete it to download it again"
    exit 1
fi

ADDCONT="${TEMPDIR}/addcont"
mkdir -p "${ADDCONT}/sce_sys" || exit 1
unzip -q -d "${ADDCONT}" "${ZIP}" || exit 1
cp "${SCRIPT_DIR}/sce_sys/icon0.png" "${ADDCONT}/sce_sys/" || exit 1

# The SDK makes projects of applications, which sed turns into add-on content
cd "${ADDCONT}" || exit 1
if [[ "${CONSOLE}" == "ps4" ]]; then
    PROJECT="${TEMPDIR}/${NAME}.gp4"
    "${MKPARAM}" -i ATTRIBUTE=0 \
                 -s4 CATEGORY=ac \
                 -s48 CONTENT_ID="${CONTENT_ID}" \
                 -s4 FORMAT=obs \
                 -s128 TITLE="${TITLE}" \
                 -s12 TITLE_ID="${TITLE_ID}" \
                 -s8 VERSION=01.00 \
                 sce_sys/param.sfo || exit 1
    "${MKGP4}" -c "${CONTENT_ID}" -o "${PROJECT}" -C "${ADDCONT}" . || exit 1
    sed -i -e '/<chunk_info/,/<\/chunk_info>/d' \
           -e 's/pkg_ps4_app/pkg_ps4_ac_data/' \
           -e 's/storage_type="[^"]*" app_type="[^"]*"/entitlement_key="00000000000000000000000000000000"/' \
           "${PROJECT}" || exit 1
else
    PROJECT="${TEMPDIR}/${NAME}.gp5"
    "${MKPARAM}" -s contentId="${CONTENT_ID}" \
                 -s contentVersion=01.000.000 \
                 -s localizedParameters.defaultLanguage=en-US \
                 -s localizedParameters.en-US.titleName="${TITLE}" \
                 -s masterVersion=01.00 \
                 -s requiredSystemSoftwareVersion=0x0100000000000000 \
                 -s titleId="${TITLE_ID}" \
                 sce_sys/param.json || exit 1
    "${MKGP5}" -c "${CONTENT_ID}" -o "${PROJECT}" -C "${ADDCONT}" . || exit 1
    sed -i -e '/<chunk_info/,/<\/chunk_info>/d' \
           -e 's/prospero_app/prospero_ac/' \
           "${PROJECT}" || exit 1
fi

"${MKPKG}" -o "${SCRIPT_DIR}/${NAME}-${CONSOLE}.pkg" "${PROJECT}" || exit 1
