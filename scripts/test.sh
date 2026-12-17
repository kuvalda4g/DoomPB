#!/usr/bin/env bash
#
# Runs the DoomPB verification suite on Linux/Unix.
#
# Performs a real PureBasic syntax check, a real build, the synthetic WAD
# header/directory, lump lookup/payload, PLAYPAL/patch, framebuffer/presentation,
# COLORMAP/PNAMES, TEXTURE1/TEXTURE2 definition, composite wall-texture,
# flat/sprite namespace, vanilla map binary and map loader/validation unit
# tests, M2 end-to-end resource/map integration tests, M3-01 fixed-point tests
# and optional IWAD harness, M3-02 BAM angle/exact-table/geometry tests with
# synthetic and optional IWAD integration, M3-03 deterministic BSP traversal
# unit B01-B48, its synthetic WAD/level/camera/trace integration I01-I03 and
# optional real-IWAD I04, M3-04 screen-projection/wall-clipping/occlusion unit
# WC01-WC52, its synthetic WAD/level/camera/online-visibility integration
# I01-I03 and optional real-IWAD catalog-aware I04, M3-05 vertical wall
# projection/tier rendering unit WP01-WP56, its synthetic WAD/level/camera/
# frame integration WI01-WI03 and optional real-IWAD wall-render WI04, M3-06
# textured wall-column/vanilla-lighting unit WT01-WT60, its synthetic texture/
# COLORMAP integration TI01-TI03 and optional real-IWAD textured TI04, M3-07
# synthetic release integration MR01-MR36 and RI01-RI03, optional real-IWAD
# release integration RI04, BEN01 wall-only frame timing, M4-01 visplane/
# real-flat unit PL01-PL60, its synthetic combined wall+flat integration
# PI01-PI03 and optional real-IWAD combined walls+flats PI04, and smoke tests
# against the produced executable: --version, --help, no-argument startup,
# unknown-option handling, --lump-info argument validation and nonblocking
# --show-title failures. No commercial game data and no display are needed for
# the synthetic suite. When IWAD_PATH points at an owner-owned legal IWAD,
# optional M3-03 I04, M3-04 I04, M3-05 WI04, M3-06 TI04, M3-07 RI04, M4-01 PI04
# and --map-info CLI checks additionally run read-only.
#
# Exit code 0 means every check passed; 1 means at least one check failed.

set -u
set -o pipefail

SCRIPT_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" >/dev/null 2>&1 && pwd)"
REPO_ROOT="$(cd -- "${SCRIPT_DIR}/.." >/dev/null 2>&1 && pwd)"
BUILD_SCRIPT="${SCRIPT_DIR}/build.sh"
BIN="${REPO_ROOT}/build/DoomPB"
UNIT_TEST_BIN="${REPO_ROOT}/build/DoomPB-WadTests"
LUMP_TEST_BIN="${REPO_ROOT}/build/DoomPB-WadLumpTests"
GRAPHICS_TEST_BIN="${REPO_ROOT}/build/DoomPB-WadGraphicsTests"
DISPLAY_TEST_BIN="${REPO_ROOT}/build/DoomPB-WadDisplayTests"
RESOURCE_TEST_BIN="${REPO_ROOT}/build/DoomPB-WadResourceTests"
TEXTURE_DEF_TEST_BIN="${REPO_ROOT}/build/DoomPB-WadTextureDefsTests"
COMPOSITE_TEST_BIN="${REPO_ROOT}/build/DoomPB-WadCompositeTests"
FLAT_SPRITE_TEST_BIN="${REPO_ROOT}/build/DoomPB-WadFlatSpriteTests"
MAP_TYPES_TEST_BIN="${REPO_ROOT}/build/DoomPB-WadMapTypesTests"
MAP_LOADER_TEST_BIN="${REPO_ROOT}/build/DoomPB-WadMapLoaderTests"
INTEGRATION_TEST_BIN="${REPO_ROOT}/build/DoomPB-M2IntegrationTests"
FIXED_TEST_BIN="${REPO_ROOT}/build/DoomPB-FixedMathTests"
FIXED_IWAD_TEST_BIN="${REPO_ROOT}/build/DoomPB-M3FixedIwadTests"
GEOMETRY_TEST_BIN="${REPO_ROOT}/build/DoomPB-AngleGeometryTests"
GEOMETRY_INTEGRATION_TEST_BIN="${REPO_ROOT}/build/DoomPB-M3GeometryTests"
GEOMETRY_IWAD_TEST_BIN="${REPO_ROOT}/build/DoomPB-M3GeometryIwadTests"
BSP_TEST_BIN="${REPO_ROOT}/build/DoomPB-BspTraversalTests"
BSP_INTEGRATION_TEST_BIN="${REPO_ROOT}/build/DoomPB-M3BspTests"
BSP_IWAD_TEST_BIN="${REPO_ROOT}/build/DoomPB-M3BspIwadTests"
WALL_CLIPPING_TEST_BIN="${REPO_ROOT}/build/DoomPB-WallClippingTests"
WALL_CLIPPING_INTEGRATION_TEST_BIN="${REPO_ROOT}/build/DoomPB-M3WallClipTests"
WALL_CLIPPING_IWAD_TEST_BIN="${REPO_ROOT}/build/DoomPB-M3WallClipIwadTests"
WALL_PROJECTION_TEST_BIN="${REPO_ROOT}/build/DoomPB-WallProjectionTests"
WALL_RENDER_INTEGRATION_TEST_BIN="${REPO_ROOT}/build/DoomPB-M3WallRenderTests"
WALL_RENDER_IWAD_TEST_BIN="${REPO_ROOT}/build/DoomPB-M3WallRenderIwadTests"
WALL_TEXTURE_TEST_BIN="${REPO_ROOT}/build/DoomPB-WallTextureTests"
WALL_TEXTURE_INTEGRATION_TEST_BIN="${REPO_ROOT}/build/DoomPB-M3WallTextureTests"
WALL_TEXTURE_IWAD_TEST_BIN="${REPO_ROOT}/build/DoomPB-M3WallTextureIwadTests"
PLANE_TEST_BIN="${REPO_ROOT}/build/DoomPB-PlaneRenderTests"
PLANE_INTEGRATION_TEST_BIN="${REPO_ROOT}/build/DoomPB-M4PlaneTests"
PLANE_IWAD_TEST_BIN="${REPO_ROOT}/build/DoomPB-M4PlaneIwadTests"
SKY_TEST_BIN="${REPO_ROOT}/build/DoomPB-M4SkyUnitTests"
SKY_INTEGRATION_TEST_BIN="${REPO_ROOT}/build/DoomPB-M4SkyTests"
SKY_IWAD_TEST_BIN="${REPO_ROOT}/build/DoomPB-M4SkyIwadTests"
MASKED_TEST_BIN="${REPO_ROOT}/build/DoomPB-M4MaskedUnitTests"
MASKED_INTEGRATION_TEST_BIN="${REPO_ROOT}/build/DoomPB-M4MaskedTests"
MASKED_IWAD_TEST_BIN="${REPO_ROOT}/build/DoomPB-M4MaskedIwadTests"
RENDERER_CORRECTNESS_TEST_BIN="${REPO_ROOT}/build/DoomPB-RendererCorrectnessTests"
RENDERER_CORRECTNESS_INTEGRATION_TEST_BIN="${REPO_ROOT}/build/DoomPB-M4RendererCorrectnessTests"
RENDERER_REPLAY_IWAD_TEST_BIN="${REPO_ROOT}/build/DoomPB-M4RendererReplayIwadTests"
RENDERER_SWEEP_IWAD_TEST_BIN="${REPO_ROOT}/build/DoomPB-M4RendererSweepIwadTests"
M3_RELEASE_TEST_BIN="${REPO_ROOT}/build/DoomPB-M3ReleaseTests"
M3_RELEASE_IWAD_TEST_BIN="${REPO_ROOT}/build/DoomPB-M3ReleaseIwadTests"
M3_RELEASE_BENCHMARK_BIN="${REPO_ROOT}/build/DoomPB-M3ReleaseBenchmark"
IWAD_PATH="${IWAD_PATH:-}"
CHECKS=0
FAILURES=0
LAST_STATUS=0

run_build() {
    # Invoke through bash so a missing executable bit cannot break the tests.
    bash "${BUILD_SCRIPT}" "$@"
    LAST_STATUS=$?
}

# check_case <description> <expected-exit> <expected-egrep-pattern> [args...]
check_case() {
    local description="$1"
    local expected_status="$2"
    local pattern="$3"
    shift 3

    local output status
    output="$("${BIN}" "$@" 2>&1)"
    status=$?
    CHECKS=$((CHECKS + 1))

    if [ "${status}" -ne "${expected_status}" ]; then
        printf 'FAIL: %s (expected exit %s, got %s)\n' \
            "${description}" "${expected_status}" "${status}" >&2
        FAILURES=$((FAILURES + 1))
        return
    fi

    if [ -n "${pattern}" ] && ! printf '%s\n' "${output}" | grep -Eq -- "${pattern}"; then
        printf 'FAIL: %s (output did not match /%s/):\n%s\n' \
            "${description}" "${pattern}" "${output}" >&2
        FAILURES=$((FAILURES + 1))
        return
    fi

    printf 'PASS: %s\n' "${description}"
}

printf '== Syntax check ==\n'
run_build --check
CHECKS=$((CHECKS + 1))
if [ "${LAST_STATUS}" -eq 0 ]; then
    printf 'PASS: PureBasic syntax check exits with 0\n'
else
    printf 'FAIL: PureBasic syntax check exits with %s\n' "${LAST_STATUS}" >&2
    FAILURES=$((FAILURES + 1))
    printf 'Aborting: syntax check failed.\n' >&2
    exit 1
fi

printf '\n== Build ==\n'
run_build
CHECKS=$((CHECKS + 1))
if [ "${LAST_STATUS}" -eq 0 ]; then
    printf 'PASS: PureBasic build exits with 0\n'
else
    printf 'FAIL: PureBasic build exits with %s\n' "${LAST_STATUS}" >&2
    FAILURES=$((FAILURES + 1))
    printf 'Aborting: build failed.\n' >&2
    exit 1
fi

CHECKS=$((CHECKS + 1))
if [ -f "${BIN}" ]; then
    printf 'PASS: build output exists: %s\n' "${BIN}"
else
    printf 'FAIL: build output missing: %s\n' "${BIN}" >&2
    FAILURES=$((FAILURES + 1))
    printf 'Aborting: build output missing.\n' >&2
    exit 1
fi

printf '\n== WAD unit test build ==\n'
run_build --check --test
CHECKS=$((CHECKS + 1))
if [ "${LAST_STATUS}" -eq 0 ]; then
    printf 'PASS: WAD test syntax check exits with 0\n'
else
    printf 'FAIL: WAD test syntax check exits with %s\n' "${LAST_STATUS}" >&2
    FAILURES=$((FAILURES + 1))
    printf 'Aborting: WAD test syntax check failed.\n' >&2
    exit 1
fi

run_build --test
CHECKS=$((CHECKS + 1))
if [ "${LAST_STATUS}" -eq 0 ]; then
    printf 'PASS: WAD test build exits with 0\n'
else
    printf 'FAIL: WAD test build exits with %s\n' "${LAST_STATUS}" >&2
    FAILURES=$((FAILURES + 1))
    printf 'Aborting: WAD test build failed.\n' >&2
    exit 1
fi

CHECKS=$((CHECKS + 1))
if [ -f "${UNIT_TEST_BIN}" ]; then
    printf 'PASS: WAD test output exists: %s\n' "${UNIT_TEST_BIN}"
else
    printf 'FAIL: WAD test output missing: %s\n' "${UNIT_TEST_BIN}" >&2
    FAILURES=$((FAILURES + 1))
    printf 'Aborting: WAD test output missing.\n' >&2
    exit 1
fi

printf '\n== WAD header/directory unit tests ==\n'
"${UNIT_TEST_BIN}"
unit_status=$?
CHECKS=$((CHECKS + 1))
if [ "${unit_status}" -eq 0 ]; then
    printf 'PASS: synthetic WAD tests exit with 0\n'
else
    printf 'FAIL: synthetic WAD tests exit with %s\n' "${unit_status}" >&2
    FAILURES=$((FAILURES + 1))
fi

printf '\n== WAD lump lookup/payload test build ==\n'
run_build --check --lump-test
CHECKS=$((CHECKS + 1))
if [ "${LAST_STATUS}" -eq 0 ]; then
    printf 'PASS: WAD lump test syntax check exits with 0\n'
else
    printf 'FAIL: WAD lump test syntax check exits with %s\n' "${LAST_STATUS}" >&2
    FAILURES=$((FAILURES + 1))
    printf 'Aborting: WAD lump test syntax check failed.\n' >&2
    exit 1
fi

run_build --lump-test
CHECKS=$((CHECKS + 1))
if [ "${LAST_STATUS}" -eq 0 ]; then
    printf 'PASS: WAD lump test build exits with 0\n'
else
    printf 'FAIL: WAD lump test build exits with %s\n' "${LAST_STATUS}" >&2
    FAILURES=$((FAILURES + 1))
    printf 'Aborting: WAD lump test build failed.\n' >&2
    exit 1
fi

CHECKS=$((CHECKS + 1))
if [ -f "${LUMP_TEST_BIN}" ]; then
    printf 'PASS: WAD lump test output exists: %s\n' "${LUMP_TEST_BIN}"
else
    printf 'FAIL: WAD lump test output missing: %s\n' "${LUMP_TEST_BIN}" >&2
    FAILURES=$((FAILURES + 1))
    printf 'Aborting: WAD lump test output missing.\n' >&2
    exit 1
fi

printf '\n== WAD lump lookup/payload unit tests ==\n'
"${LUMP_TEST_BIN}"
lump_status=$?
CHECKS=$((CHECKS + 1))
if [ "${lump_status}" -eq 0 ]; then
    printf 'PASS: synthetic WAD lump tests exit with 0\n'
else
    printf 'FAIL: synthetic WAD lump tests exit with %s\n' "${lump_status}" >&2
    FAILURES=$((FAILURES + 1))
fi

printf '\n== WAD graphics decoder test build ==\n'
run_build --check --graphics-test
CHECKS=$((CHECKS + 1))
if [ "${LAST_STATUS}" -eq 0 ]; then
    printf 'PASS: WAD graphics test syntax check exits with 0\n'
else
    printf 'FAIL: WAD graphics test syntax check exits with %s\n' "${LAST_STATUS}" >&2
    FAILURES=$((FAILURES + 1))
    printf 'Aborting: WAD graphics test syntax check failed.\n' >&2
    exit 1
fi

run_build --graphics-test
CHECKS=$((CHECKS + 1))
if [ "${LAST_STATUS}" -eq 0 ]; then
    printf 'PASS: WAD graphics test build exits with 0\n'
else
    printf 'FAIL: WAD graphics test build exits with %s\n' "${LAST_STATUS}" >&2
    FAILURES=$((FAILURES + 1))
    printf 'Aborting: WAD graphics test build failed.\n' >&2
    exit 1
fi

CHECKS=$((CHECKS + 1))
if [ -f "${GRAPHICS_TEST_BIN}" ]; then
    printf 'PASS: WAD graphics test output exists: %s\n' "${GRAPHICS_TEST_BIN}"
else
    printf 'FAIL: WAD graphics test output missing: %s\n' "${GRAPHICS_TEST_BIN}" >&2
    FAILURES=$((FAILURES + 1))
    printf 'Aborting: WAD graphics test output missing.\n' >&2
    exit 1
fi

printf '\n== WAD PLAYPAL/patch decoder unit tests ==\n'
"${GRAPHICS_TEST_BIN}"
graphics_status=$?
CHECKS=$((CHECKS + 1))
if [ "${graphics_status}" -eq 0 ]; then
    printf 'PASS: synthetic WAD graphics tests exit with 0\n'
else
    printf 'FAIL: synthetic WAD graphics tests exit with %s\n' "${graphics_status}" >&2
    FAILURES=$((FAILURES + 1))
fi

printf '\n== WAD framebuffer/presentation test build ==\n'
run_build --check --display-test
CHECKS=$((CHECKS + 1))
if [ "${LAST_STATUS}" -eq 0 ]; then
    printf 'PASS: WAD display test syntax check exits with 0\n'
else
    printf 'FAIL: WAD display test syntax check exits with %s\n' "${LAST_STATUS}" >&2
    FAILURES=$((FAILURES + 1))
    printf 'Aborting: WAD display test syntax check failed.\n' >&2
    exit 1
fi

run_build --display-test
CHECKS=$((CHECKS + 1))
if [ "${LAST_STATUS}" -eq 0 ]; then
    printf 'PASS: WAD display test build exits with 0\n'
else
    printf 'FAIL: WAD display test build exits with %s\n' "${LAST_STATUS}" >&2
    FAILURES=$((FAILURES + 1))
    printf 'Aborting: WAD display test build failed.\n' >&2
    exit 1
fi

CHECKS=$((CHECKS + 1))
if [ -f "${DISPLAY_TEST_BIN}" ]; then
    printf 'PASS: WAD display test output exists: %s\n' "${DISPLAY_TEST_BIN}"
else
    printf 'FAIL: WAD display test output missing: %s\n' "${DISPLAY_TEST_BIN}" >&2
    FAILURES=$((FAILURES + 1))
    printf 'Aborting: WAD display test output missing.\n' >&2
    exit 1
fi

printf '\n== WAD framebuffer/presentation unit tests ==\n'
"${DISPLAY_TEST_BIN}"
display_status=$?
CHECKS=$((CHECKS + 1))
if [ "${display_status}" -eq 0 ]; then
    printf 'PASS: synthetic WAD display tests exit with 0\n'
else
    printf 'FAIL: synthetic WAD display tests exit with %s\n' "${display_status}" >&2
    FAILURES=$((FAILURES + 1))
fi

printf '\n== WAD COLORMAP/PNAMES test build ==\n'
run_build --check --resource-test
CHECKS=$((CHECKS + 1))
if [ "${LAST_STATUS}" -eq 0 ]; then
    printf 'PASS: WAD resource test syntax check exits with 0\n'
else
    printf 'FAIL: WAD resource test syntax check exits with %s\n' "${LAST_STATUS}" >&2
    FAILURES=$((FAILURES + 1))
    printf 'Aborting: WAD resource test syntax check failed.\n' >&2
    exit 1
fi

run_build --resource-test
CHECKS=$((CHECKS + 1))
if [ "${LAST_STATUS}" -eq 0 ]; then
    printf 'PASS: WAD resource test build exits with 0\n'
else
    printf 'FAIL: WAD resource test build exits with %s\n' "${LAST_STATUS}" >&2
    FAILURES=$((FAILURES + 1))
    printf 'Aborting: WAD resource test build failed.\n' >&2
    exit 1
fi

CHECKS=$((CHECKS + 1))
if [ -f "${RESOURCE_TEST_BIN}" ]; then
    printf 'PASS: WAD resource test output exists: %s\n' "${RESOURCE_TEST_BIN}"
else
    printf 'FAIL: WAD resource test output missing: %s\n' "${RESOURCE_TEST_BIN}" >&2
    FAILURES=$((FAILURES + 1))
    printf 'Aborting: WAD resource test output missing.\n' >&2
    exit 1
fi

printf '\n== WAD COLORMAP/PNAMES unit tests ==\n'
"${RESOURCE_TEST_BIN}"
resource_status=$?
CHECKS=$((CHECKS + 1))
if [ "${resource_status}" -eq 0 ]; then
    printf 'PASS: synthetic WAD resource tests exit with 0\n'
else
    printf 'FAIL: synthetic WAD resource tests exit with %s\n' "${resource_status}" >&2
    FAILURES=$((FAILURES + 1))
fi

printf '\n== WAD TEXTURE1/TEXTURE2 test build ==\n'
run_build --check --texture-def-test
CHECKS=$((CHECKS + 1))
if [ "${LAST_STATUS}" -eq 0 ]; then
    printf 'PASS: WAD texture definition test syntax check exits with 0\n'
else
    printf 'FAIL: WAD texture definition test syntax check exits with %s\n' "${LAST_STATUS}" >&2
    FAILURES=$((FAILURES + 1))
    printf 'Aborting: WAD texture definition test syntax check failed.\n' >&2
    exit 1
fi

run_build --texture-def-test
CHECKS=$((CHECKS + 1))
if [ "${LAST_STATUS}" -eq 0 ]; then
    printf 'PASS: WAD texture definition test build exits with 0\n'
else
    printf 'FAIL: WAD texture definition test build exits with %s\n' "${LAST_STATUS}" >&2
    FAILURES=$((FAILURES + 1))
    printf 'Aborting: WAD texture definition test build failed.\n' >&2
    exit 1
fi

CHECKS=$((CHECKS + 1))
if [ -f "${TEXTURE_DEF_TEST_BIN}" ]; then
    printf 'PASS: WAD texture definition test output exists: %s\n' "${TEXTURE_DEF_TEST_BIN}"
else
    printf 'FAIL: WAD texture definition test output missing: %s\n' "${TEXTURE_DEF_TEST_BIN}" >&2
    FAILURES=$((FAILURES + 1))
    printf 'Aborting: WAD texture definition test output missing.\n' >&2
    exit 1
fi

printf '\n== WAD TEXTURE1/TEXTURE2 unit tests ==\n'
"${TEXTURE_DEF_TEST_BIN}"
texture_status=$?
CHECKS=$((CHECKS + 1))
if [ "${texture_status}" -eq 0 ]; then
    printf 'PASS: synthetic WAD texture definition tests exit with 0\n'
else
    printf 'FAIL: synthetic WAD texture definition tests exit with %s\n' "${texture_status}" >&2
    FAILURES=$((FAILURES + 1))
fi

printf '\n== WAD composite texture test build ==\n'
run_build --check --composite-test
CHECKS=$((CHECKS + 1))
if [ "${LAST_STATUS}" -eq 0 ]; then
    printf 'PASS: WAD composite test syntax check exits with 0\n'
else
    printf 'FAIL: WAD composite test syntax check exits with %s\n' "${LAST_STATUS}" >&2
    FAILURES=$((FAILURES + 1))
    printf 'Aborting: WAD composite test syntax check failed.\n' >&2
    exit 1
fi

run_build --composite-test
CHECKS=$((CHECKS + 1))
if [ "${LAST_STATUS}" -eq 0 ]; then
    printf 'PASS: WAD composite test build exits with 0\n'
else
    printf 'FAIL: WAD composite test build exits with %s\n' "${LAST_STATUS}" >&2
    FAILURES=$((FAILURES + 1))
    printf 'Aborting: WAD composite test build failed.\n' >&2
    exit 1
fi

CHECKS=$((CHECKS + 1))
if [ -f "${COMPOSITE_TEST_BIN}" ]; then
    printf 'PASS: WAD composite test output exists: %s\n' "${COMPOSITE_TEST_BIN}"
else
    printf 'FAIL: WAD composite test output missing: %s\n' "${COMPOSITE_TEST_BIN}" >&2
    FAILURES=$((FAILURES + 1))
    printf 'Aborting: WAD composite test output missing.\n' >&2
    exit 1
fi

printf '\n== WAD composite texture unit tests ==\n'
"${COMPOSITE_TEST_BIN}"
composite_status=$?
CHECKS=$((CHECKS + 1))
if [ "${composite_status}" -eq 0 ]; then
    printf 'PASS: synthetic WAD composite tests exit with 0\n'
else
    printf 'FAIL: synthetic WAD composite tests exit with %s\n' "${composite_status}" >&2
    FAILURES=$((FAILURES + 1))
fi

printf '\n== WAD flat/sprite namespace test build ==\n'
run_build --check --flat-sprite-test
CHECKS=$((CHECKS + 1))
if [ "${LAST_STATUS}" -eq 0 ]; then
    printf 'PASS: WAD flat/sprite test syntax check exits with 0\n'
else
    printf 'FAIL: WAD flat/sprite test syntax check exits with %s\n' "${LAST_STATUS}" >&2
    FAILURES=$((FAILURES + 1))
    printf 'Aborting: WAD flat/sprite test syntax check failed.\n' >&2
    exit 1
fi

run_build --flat-sprite-test
CHECKS=$((CHECKS + 1))
if [ "${LAST_STATUS}" -eq 0 ]; then
    printf 'PASS: WAD flat/sprite test build exits with 0\n'
else
    printf 'FAIL: WAD flat/sprite test build exits with %s\n' "${LAST_STATUS}" >&2
    FAILURES=$((FAILURES + 1))
    printf 'Aborting: WAD flat/sprite test build failed.\n' >&2
    exit 1
fi

CHECKS=$((CHECKS + 1))
if [ -f "${FLAT_SPRITE_TEST_BIN}" ]; then
    printf 'PASS: WAD flat/sprite test output exists: %s\n' "${FLAT_SPRITE_TEST_BIN}"
else
    printf 'FAIL: WAD flat/sprite test output missing: %s\n' "${FLAT_SPRITE_TEST_BIN}" >&2
    FAILURES=$((FAILURES + 1))
    printf 'Aborting: WAD flat/sprite test output missing.\n' >&2
    exit 1
fi

printf '\n== WAD flat/sprite unit tests ==\n'
"${FLAT_SPRITE_TEST_BIN}"
flat_sprite_status=$?
CHECKS=$((CHECKS + 1))
if [ "${flat_sprite_status}" -eq 0 ]; then
    printf 'PASS: synthetic WAD flat/sprite tests exit with 0\n'
else
    printf 'FAIL: synthetic WAD flat/sprite tests exit with %s\n' "${flat_sprite_status}" >&2
    FAILURES=$((FAILURES + 1))
fi

printf '\n== WAD map binary test build ==\n'
run_build --check --map-types-test
CHECKS=$((CHECKS + 1))
if [ "${LAST_STATUS}" -eq 0 ]; then
    printf 'PASS: WAD map types test syntax check exits with 0\n'
else
    printf 'FAIL: WAD map types test syntax check exits with %s\n' "${LAST_STATUS}" >&2
    FAILURES=$((FAILURES + 1))
    printf 'Aborting: WAD map types test syntax check failed.\n' >&2
    exit 1
fi

run_build --map-types-test
CHECKS=$((CHECKS + 1))
if [ "${LAST_STATUS}" -eq 0 ]; then
    printf 'PASS: WAD map types test build exits with 0\n'
else
    printf 'FAIL: WAD map types test build exits with %s\n' "${LAST_STATUS}" >&2
    FAILURES=$((FAILURES + 1))
    printf 'Aborting: WAD map types test build failed.\n' >&2
    exit 1
fi

CHECKS=$((CHECKS + 1))
if [ -f "${MAP_TYPES_TEST_BIN}" ]; then
    printf 'PASS: WAD map types test output exists: %s\n' "${MAP_TYPES_TEST_BIN}"
else
    printf 'FAIL: WAD map types test output missing: %s\n' "${MAP_TYPES_TEST_BIN}" >&2
    FAILURES=$((FAILURES + 1))
    printf 'Aborting: WAD map types test output missing.\n' >&2
    exit 1
fi

printf '\n== WAD map binary unit tests ==\n'
"${MAP_TYPES_TEST_BIN}"
map_types_status=$?
CHECKS=$((CHECKS + 1))
if [ "${map_types_status}" -eq 0 ]; then
    printf 'PASS: synthetic WAD map binary tests exit with 0\n'
else
    printf 'FAIL: synthetic WAD map binary tests exit with %s\n' "${map_types_status}" >&2
    FAILURES=$((FAILURES + 1))
fi

printf '\n== WAD map loader/validation test build ==\n'
run_build --check --map-loader-test
CHECKS=$((CHECKS + 1))
if [ "${LAST_STATUS}" -eq 0 ]; then
    printf 'PASS: WAD map loader test syntax check exits with 0\n'
else
    printf 'FAIL: WAD map loader test syntax check exits with %s\n' "${LAST_STATUS}" >&2
    FAILURES=$((FAILURES + 1))
    printf 'Aborting: WAD map loader test syntax check failed.\n' >&2
    exit 1
fi

run_build --map-loader-test
CHECKS=$((CHECKS + 1))
if [ "${LAST_STATUS}" -eq 0 ]; then
    printf 'PASS: WAD map loader test build exits with 0\n'
else
    printf 'FAIL: WAD map loader test build exits with %s\n' "${LAST_STATUS}" >&2
    FAILURES=$((FAILURES + 1))
    printf 'Aborting: WAD map loader test build failed.\n' >&2
    exit 1
fi

CHECKS=$((CHECKS + 1))
if [ -f "${MAP_LOADER_TEST_BIN}" ]; then
    printf 'PASS: WAD map loader test output exists: %s\n' "${MAP_LOADER_TEST_BIN}"
else
    printf 'FAIL: WAD map loader test output missing: %s\n' "${MAP_LOADER_TEST_BIN}" >&2
    FAILURES=$((FAILURES + 1))
    printf 'Aborting: WAD map loader test output missing.\n' >&2
    exit 1
fi

printf '\n== WAD map loader/validation unit tests ==\n'
"${MAP_LOADER_TEST_BIN}"
map_loader_status=$?
CHECKS=$((CHECKS + 1))
if [ "${map_loader_status}" -eq 0 ]; then
    printf 'PASS: synthetic WAD map loader tests exit with 0\n'
else
    printf 'FAIL: synthetic WAD map loader tests exit with %s\n' "${map_loader_status}" >&2
    FAILURES=$((FAILURES + 1))
fi

printf '\n== M3-01 fixed-point math test build ==\n'
run_build --check --fixed-test
CHECKS=$((CHECKS + 1))
if [ "${LAST_STATUS}" -eq 0 ]; then
    printf 'PASS: M3 fixed-point test syntax check exits with 0\n'
else
    printf 'FAIL: M3 fixed-point test syntax check exits with %s\n' "${LAST_STATUS}" >&2
    FAILURES=$((FAILURES + 1))
    printf 'Aborting: M3 fixed-point test syntax check failed.\n' >&2
    exit 1
fi

run_build --fixed-test
CHECKS=$((CHECKS + 1))
if [ "${LAST_STATUS}" -eq 0 ]; then
    printf 'PASS: M3 fixed-point test build exits with 0\n'
else
    printf 'FAIL: M3 fixed-point test build exits with %s\n' "${LAST_STATUS}" >&2
    FAILURES=$((FAILURES + 1))
    printf 'Aborting: M3 fixed-point test build failed.\n' >&2
    exit 1
fi

CHECKS=$((CHECKS + 1))
if [ -f "${FIXED_TEST_BIN}" ]; then
    printf 'PASS: M3 fixed-point test output exists: %s\n' "${FIXED_TEST_BIN}"
else
    printf 'FAIL: M3 fixed-point test output missing: %s\n' "${FIXED_TEST_BIN}" >&2
    FAILURES=$((FAILURES + 1))
    printf 'Aborting: M3 fixed-point test output missing.\n' >&2
    exit 1
fi

printf '\n== M3-01 fixed-point math unit tests ==\n'
"${FIXED_TEST_BIN}"
fixed_status=$?
CHECKS=$((CHECKS + 1))
if [ "${fixed_status}" -eq 0 ]; then
    printf 'PASS: synthetic M3 fixed-point tests exit with 0\n'
else
    printf 'FAIL: synthetic M3 fixed-point tests exit with %s\n' "${fixed_status}" >&2
    FAILURES=$((FAILURES + 1))
fi

printf '\n== M3-01 optional IWAD fixed-point test build ==\n'
run_build --check --fixed-iwad-test
CHECKS=$((CHECKS + 1))
if [ "${LAST_STATUS}" -eq 0 ]; then
    printf 'PASS: M3 optional IWAD fixed-point test syntax check exits with 0\n'
else
    printf 'FAIL: M3 optional IWAD fixed-point test syntax check exits with %s\n' "${LAST_STATUS}" >&2
    FAILURES=$((FAILURES + 1))
    printf 'Aborting: M3 optional IWAD fixed-point test syntax check failed.\n' >&2
    exit 1
fi

run_build --fixed-iwad-test
CHECKS=$((CHECKS + 1))
if [ "${LAST_STATUS}" -eq 0 ]; then
    printf 'PASS: M3 optional IWAD fixed-point test build exits with 0\n'
else
    printf 'FAIL: M3 optional IWAD fixed-point test build exits with %s\n' "${LAST_STATUS}" >&2
    FAILURES=$((FAILURES + 1))
    printf 'Aborting: M3 optional IWAD fixed-point test build failed.\n' >&2
    exit 1
fi

CHECKS=$((CHECKS + 1))
if [ -f "${FIXED_IWAD_TEST_BIN}" ]; then
    printf 'PASS: M3 optional IWAD fixed-point test output exists: %s\n' "${FIXED_IWAD_TEST_BIN}"
else
    printf 'FAIL: M3 optional IWAD fixed-point test output missing: %s\n' "${FIXED_IWAD_TEST_BIN}" >&2
    FAILURES=$((FAILURES + 1))
    printf 'Aborting: M3 optional IWAD fixed-point test output missing.\n' >&2
    exit 1
fi

printf '\n== M3-01 optional IWAD fixed-point tests (no local path) ==\n'
fixed_iwad_output="$("${FIXED_IWAD_TEST_BIN}" 2>&1)"
fixed_iwad_status=$?
CHECKS=$((CHECKS + 1))
if [ "${fixed_iwad_status}" -eq 0 ]; then
    printf 'PASS: optional IWAD fixed-point tests exit with 0 without a WAD path\n'
else
    printf 'FAIL: optional IWAD fixed-point tests exit with %s\n' "${fixed_iwad_status}" >&2
    FAILURES=$((FAILURES + 1))
fi

CHECKS=$((CHECKS + 1))
if printf '%s\n' "${fixed_iwad_output}" | grep -Eq -- 'NOT RUN'; then
    printf 'PASS: optional IWAD fixed-point tests report NOT RUN without a path\n'
else
    printf 'FAIL: optional IWAD fixed-point tests did not report NOT RUN\n%s\n' \
        "${fixed_iwad_output}" >&2
    FAILURES=$((FAILURES + 1))
fi

printf '\n== M3-02 angle/geometry unit test build ==\n'
run_build --check --geometry-test
CHECKS=$((CHECKS + 1))
if [ "${LAST_STATUS}" -eq 0 ]; then
    printf 'PASS: M3-02 angle/geometry test syntax check exits with 0\n'
else
    printf 'FAIL: M3-02 angle/geometry test syntax check exits with %s\n' "${LAST_STATUS}" >&2
    FAILURES=$((FAILURES + 1))
    printf 'Aborting: M3-02 angle/geometry test syntax check failed.\n' >&2
    exit 1
fi

run_build --geometry-test
CHECKS=$((CHECKS + 1))
if [ "${LAST_STATUS}" -eq 0 ]; then
    printf 'PASS: M3-02 angle/geometry test build exits with 0\n'
else
    printf 'FAIL: M3-02 angle/geometry test build exits with %s\n' "${LAST_STATUS}" >&2
    FAILURES=$((FAILURES + 1))
    printf 'Aborting: M3-02 angle/geometry test build failed.\n' >&2
    exit 1
fi

CHECKS=$((CHECKS + 1))
if [ -f "${GEOMETRY_TEST_BIN}" ]; then
    printf 'PASS: M3-02 angle/geometry test output exists: %s\n' "${GEOMETRY_TEST_BIN}"
else
    printf 'FAIL: M3-02 angle/geometry test output missing: %s\n' "${GEOMETRY_TEST_BIN}" >&2
    FAILURES=$((FAILURES + 1))
    printf 'Aborting: M3-02 angle/geometry test output missing.\n' >&2
    exit 1
fi

printf '\n== M3-02 angle/geometry unit tests ==\n'
"${GEOMETRY_TEST_BIN}"
geometry_status=$?
CHECKS=$((CHECKS + 1))
if [ "${geometry_status}" -eq 0 ]; then
    printf 'PASS: synthetic M3-02 angle/geometry tests exit with 0\n'
else
    printf 'FAIL: synthetic M3-02 angle/geometry tests exit with %s\n' "${geometry_status}" >&2
    FAILURES=$((FAILURES + 1))
fi

printf '\n== M3-02 synthetic geometry integration test build ==\n'
run_build --check --geometry-integration-test
CHECKS=$((CHECKS + 1))
if [ "${LAST_STATUS}" -eq 0 ]; then
    printf 'PASS: M3-02 synthetic geometry integration test syntax check exits with 0\n'
else
    printf 'FAIL: M3-02 synthetic geometry integration test syntax check exits with %s\n' "${LAST_STATUS}" >&2
    FAILURES=$((FAILURES + 1))
    printf 'Aborting: M3-02 synthetic geometry integration test syntax check failed.\n' >&2
    exit 1
fi

run_build --geometry-integration-test
CHECKS=$((CHECKS + 1))
if [ "${LAST_STATUS}" -eq 0 ]; then
    printf 'PASS: M3-02 synthetic geometry integration test build exits with 0\n'
else
    printf 'FAIL: M3-02 synthetic geometry integration test build exits with %s\n' "${LAST_STATUS}" >&2
    FAILURES=$((FAILURES + 1))
    printf 'Aborting: M3-02 synthetic geometry integration test build failed.\n' >&2
    exit 1
fi

CHECKS=$((CHECKS + 1))
if [ -f "${GEOMETRY_INTEGRATION_TEST_BIN}" ]; then
    printf 'PASS: M3-02 synthetic geometry integration test output exists: %s\n' "${GEOMETRY_INTEGRATION_TEST_BIN}"
else
    printf 'FAIL: M3-02 synthetic geometry integration test output missing: %s\n' "${GEOMETRY_INTEGRATION_TEST_BIN}" >&2
    FAILURES=$((FAILURES + 1))
    printf 'Aborting: M3-02 synthetic geometry integration test output missing.\n' >&2
    exit 1
fi

printf '\n== M3-02 synthetic geometry integration tests ==\n'
"${GEOMETRY_INTEGRATION_TEST_BIN}"
geometry_integration_status=$?
CHECKS=$((CHECKS + 1))
if [ "${geometry_integration_status}" -eq 0 ]; then
    printf 'PASS: synthetic M3-02 geometry integration tests exit with 0\n'
else
    printf 'FAIL: synthetic M3-02 geometry integration tests exit with %s\n' "${geometry_integration_status}" >&2
    FAILURES=$((FAILURES + 1))
fi

printf '\n== M3-02 optional IWAD angle/geometry test build ==\n'
run_build --check --geometry-iwad-test
CHECKS=$((CHECKS + 1))
if [ "${LAST_STATUS}" -eq 0 ]; then
    printf 'PASS: M3-02 optional IWAD geometry test syntax check exits with 0\n'
else
    printf 'FAIL: M3-02 optional IWAD geometry test syntax check exits with %s\n' "${LAST_STATUS}" >&2
    FAILURES=$((FAILURES + 1))
    printf 'Aborting: M3-02 optional IWAD geometry test syntax check failed.\n' >&2
    exit 1
fi

run_build --geometry-iwad-test
CHECKS=$((CHECKS + 1))
if [ "${LAST_STATUS}" -eq 0 ]; then
    printf 'PASS: M3-02 optional IWAD geometry test build exits with 0\n'
else
    printf 'FAIL: M3-02 optional IWAD geometry test build exits with %s\n' "${LAST_STATUS}" >&2
    FAILURES=$((FAILURES + 1))
    printf 'Aborting: M3-02 optional IWAD geometry test build failed.\n' >&2
    exit 1
fi

CHECKS=$((CHECKS + 1))
if [ -f "${GEOMETRY_IWAD_TEST_BIN}" ]; then
    printf 'PASS: M3-02 optional IWAD geometry test output exists: %s\n' "${GEOMETRY_IWAD_TEST_BIN}"
else
    printf 'FAIL: M3-02 optional IWAD geometry test output missing: %s\n' "${GEOMETRY_IWAD_TEST_BIN}" >&2
    FAILURES=$((FAILURES + 1))
    printf 'Aborting: M3-02 optional IWAD geometry test output missing.\n' >&2
    exit 1
fi

printf '\n== M3-02 optional IWAD angle/geometry tests (no local path) ==\n'
geometry_iwad_output="$("${GEOMETRY_IWAD_TEST_BIN}" 2>&1)"
geometry_iwad_status=$?
CHECKS=$((CHECKS + 1))
if [ "${geometry_iwad_status}" -eq 0 ]; then
    printf 'PASS: optional IWAD geometry tests exit with 0 without a WAD path\n'
else
    printf 'FAIL: optional IWAD geometry tests exit with %s\n' "${geometry_iwad_status}" >&2
    FAILURES=$((FAILURES + 1))
fi

CHECKS=$((CHECKS + 1))
if printf '%s\n' "${geometry_iwad_output}" | grep -Eq -- 'NOT RUN'; then
    printf 'PASS: optional IWAD geometry tests report NOT RUN without a path\n'
else
    printf 'FAIL: optional IWAD geometry tests did not report NOT RUN\n%s\n' \
        "${geometry_iwad_output}" >&2
    FAILURES=$((FAILURES + 1))
fi

printf '\n== M3-03 BSP traversal unit test build ==\n'
run_build --check --bsp-test
CHECKS=$((CHECKS + 1))
if [ "${LAST_STATUS}" -eq 0 ]; then
    printf 'PASS: M3-03 BSP unit test syntax check exits with 0\n'
else
    printf 'FAIL: M3-03 BSP unit test syntax check exits with %s\n' "${LAST_STATUS}" >&2
    FAILURES=$((FAILURES + 1))
    printf 'Aborting: M3-03 BSP unit test syntax check failed.\n' >&2
    exit 1
fi

run_build --bsp-test
CHECKS=$((CHECKS + 1))
if [ "${LAST_STATUS}" -eq 0 ]; then
    printf 'PASS: M3-03 BSP unit test build exits with 0\n'
else
    printf 'FAIL: M3-03 BSP unit test build exits with %s\n' "${LAST_STATUS}" >&2
    FAILURES=$((FAILURES + 1))
    printf 'Aborting: M3-03 BSP unit test build failed.\n' >&2
    exit 1
fi

CHECKS=$((CHECKS + 1))
if [ -f "${BSP_TEST_BIN}" ]; then
    printf 'PASS: M3-03 BSP unit test output exists: %s\n' "${BSP_TEST_BIN}"
else
    printf 'FAIL: M3-03 BSP unit test output missing: %s\n' "${BSP_TEST_BIN}" >&2
    FAILURES=$((FAILURES + 1))
    printf 'Aborting: M3-03 BSP unit test output missing.\n' >&2
    exit 1
fi

printf '\n== M3-03 BSP traversal unit tests (B01-B48) ==\n'
bsp_unit_output="$("${BSP_TEST_BIN}" 2>&1)"
bsp_unit_status=$?
CHECKS=$((CHECKS + 1))
if [ "${bsp_unit_status}" -eq 0 ]; then
    printf 'PASS: synthetic M3-03 BSP traversal tests exit with 0\n'
else
    printf 'FAIL: synthetic M3-03 BSP traversal tests exit with %s\n' "${bsp_unit_status}" >&2
    FAILURES=$((FAILURES + 1))
fi
CHECKS=$((CHECKS + 1))
if printf '%s\n' "${bsp_unit_output}" | grep -Eq -- '^Cases: 48, assertions: 669, failures: 0$'; then
    printf 'PASS: M3-03 B01-B48 runs 48 cases/669 assertions/0 failures\n'
else
    printf 'FAIL: M3-03 B01-B48 case/assertion totals differ\n%s\n' "${bsp_unit_output}" >&2
    FAILURES=$((FAILURES + 1))
fi

printf '\n== M3-03 BSP synthetic integration test build ==\n'
run_build --check --bsp-integration-test
CHECKS=$((CHECKS + 1))
if [ "${LAST_STATUS}" -eq 0 ]; then
    printf 'PASS: M3-03 BSP integration test syntax check exits with 0\n'
else
    printf 'FAIL: M3-03 BSP integration test syntax check exits with %s\n' "${LAST_STATUS}" >&2
    FAILURES=$((FAILURES + 1))
    printf 'Aborting: M3-03 BSP integration test syntax check failed.\n' >&2
    exit 1
fi

run_build --bsp-integration-test
CHECKS=$((CHECKS + 1))
if [ "${LAST_STATUS}" -eq 0 ]; then
    printf 'PASS: M3-03 BSP integration test build exits with 0\n'
else
    printf 'FAIL: M3-03 BSP integration test build exits with %s\n' "${LAST_STATUS}" >&2
    FAILURES=$((FAILURES + 1))
    printf 'Aborting: M3-03 BSP integration test build failed.\n' >&2
    exit 1
fi

CHECKS=$((CHECKS + 1))
if [ -f "${BSP_INTEGRATION_TEST_BIN}" ]; then
    printf 'PASS: M3-03 BSP integration test output exists: %s\n' "${BSP_INTEGRATION_TEST_BIN}"
else
    printf 'FAIL: M3-03 BSP integration test output missing: %s\n' "${BSP_INTEGRATION_TEST_BIN}" >&2
    FAILURES=$((FAILURES + 1))
    printf 'Aborting: M3-03 BSP integration test output missing.\n' >&2
    exit 1
fi

printf '\n== M3-03 BSP synthetic integration tests (I01-I03) ==\n'
bsp_integration_output="$("${BSP_INTEGRATION_TEST_BIN}" 2>&1)"
bsp_integration_status=$?
CHECKS=$((CHECKS + 1))
if [ "${bsp_integration_status}" -eq 0 ]; then
    printf 'PASS: synthetic M3-03 BSP integration tests exit with 0\n'
else
    printf 'FAIL: synthetic M3-03 BSP integration tests exit with %s\n' "${bsp_integration_status}" >&2
    FAILURES=$((FAILURES + 1))
fi
CHECKS=$((CHECKS + 1))
if printf '%s\n' "${bsp_integration_output}" | grep -Eq -- '^Cases: 3, assertions: 87, failures: 0$'; then
    printf 'PASS: M3-03 I01-I03 runs 3 cases/87 assertions/0 failures\n'
else
    printf 'FAIL: M3-03 I01-I03 case/assertion totals differ\n%s\n' "${bsp_integration_output}" >&2
    FAILURES=$((FAILURES + 1))
fi

printf '\n== M3-03 optional IWAD BSP integration test build ==\n'
run_build --check --bsp-iwad-test
CHECKS=$((CHECKS + 1))
if [ "${LAST_STATUS}" -eq 0 ]; then
    printf 'PASS: M3-03 optional IWAD BSP test syntax check exits with 0\n'
else
    printf 'FAIL: M3-03 optional IWAD BSP test syntax check exits with %s\n' "${LAST_STATUS}" >&2
    FAILURES=$((FAILURES + 1))
    printf 'Aborting: M3-03 optional IWAD BSP test syntax check failed.\n' >&2
    exit 1
fi

run_build --bsp-iwad-test
CHECKS=$((CHECKS + 1))
if [ "${LAST_STATUS}" -eq 0 ]; then
    printf 'PASS: M3-03 optional IWAD BSP test build exits with 0\n'
else
    printf 'FAIL: M3-03 optional IWAD BSP test build exits with %s\n' "${LAST_STATUS}" >&2
    FAILURES=$((FAILURES + 1))
    printf 'Aborting: M3-03 optional IWAD BSP test build failed.\n' >&2
    exit 1
fi

CHECKS=$((CHECKS + 1))
if [ -f "${BSP_IWAD_TEST_BIN}" ]; then
    printf 'PASS: M3-03 optional IWAD BSP test output exists: %s\n' "${BSP_IWAD_TEST_BIN}"
else
    printf 'FAIL: M3-03 optional IWAD BSP test output missing: %s\n' "${BSP_IWAD_TEST_BIN}" >&2
    FAILURES=$((FAILURES + 1))
    printf 'Aborting: M3-03 optional IWAD BSP test output missing.\n' >&2
    exit 1
fi

printf '\n== M3-03 optional IWAD BSP integration tests ==\n'
if [ -z "${IWAD_PATH}" ]; then
    bsp_iwad_output="$("${BSP_IWAD_TEST_BIN}" 2>&1)"
    bsp_iwad_status=$?
    CHECKS=$((CHECKS + 1))
    if [ "${bsp_iwad_status}" -eq 0 ]; then
        printf 'PASS: optional IWAD BSP tests exit with 0 without a WAD path\n'
    else
        printf 'FAIL: optional IWAD BSP tests exit with %s\n' "${bsp_iwad_status}" >&2
        FAILURES=$((FAILURES + 1))
    fi
    CHECKS=$((CHECKS + 1))
    if printf '%s\n' "${bsp_iwad_output}" | grep -Eq -- 'NOT RUN'; then
        printf 'PASS: optional IWAD BSP tests report NOT RUN without a path\n'
    else
        printf 'FAIL: optional IWAD BSP tests did not report NOT RUN\n%s\n' "${bsp_iwad_output}" >&2
        FAILURES=$((FAILURES + 1))
    fi
else
    CHECKS=$((CHECKS + 1))
    if [ -f "${IWAD_PATH}" ]; then
        printf 'PASS: explicit owner IWAD path exists\n'
    else
        printf 'FAIL: explicit owner IWAD path does not exist\n' >&2
        FAILURES=$((FAILURES + 1))
    fi
    bsp_iwad_output="$("${BSP_IWAD_TEST_BIN}" "${IWAD_PATH}" 2>&1)"
    bsp_iwad_status=$?
    CHECKS=$((CHECKS + 1))
    if [ "${bsp_iwad_status}" -eq 0 ]; then
        printf 'PASS: optional IWAD BSP E1M1/E1M2/E4M1 integration exits with 0\n'
    else
        printf 'FAIL: optional IWAD BSP integration exits with %s\n' "${bsp_iwad_status}" >&2
        FAILURES=$((FAILURES + 1))
    fi
    CHECKS=$((CHECKS + 1))
    if printf '%s\n' "${bsp_iwad_output}" | grep -Eq -- '^RESULT: PASS'; then
        printf 'PASS: optional IWAD BSP integration reports PASS\n'
    else
        printf 'FAIL: optional IWAD BSP integration did not report PASS\n%s\n' "${bsp_iwad_output}" >&2
        FAILURES=$((FAILURES + 1))
    fi
    CHECKS=$((CHECKS + 1))
    if printf '%s\n' "${bsp_iwad_output}" | grep -q -- 'E1M1: player-start camera'; then
        printf 'PASS: optional IWAD BSP integration actually ran E1M1\n'
    else
        printf 'FAIL: optional IWAD BSP integration E1M1 measurement missing\n%s\n' "${bsp_iwad_output}" >&2
        FAILURES=$((FAILURES + 1))
    fi
    CHECKS=$((CHECKS + 1))
    if printf '%s\n' "${bsp_iwad_output}" | grep -q -- 'E4M1: player-start camera'; then
        printf 'PASS: optional IWAD BSP integration actually ran E4M1\n'
    else
        printf 'FAIL: optional IWAD BSP integration E4M1 measurement missing\n%s\n' "${bsp_iwad_output}" >&2
        FAILURES=$((FAILURES + 1))
    fi
    CHECKS=$((CHECKS + 1))
    if printf '%s\n' "${bsp_iwad_output}" | grep -Eq -- 'owner IWAD remains unchanged'; then
        printf 'PASS: owner IWAD read-only size/MD5 unchanged\n'
    else
        printf 'FAIL: owner IWAD unchanged verification missing\n%s\n' "${bsp_iwad_output}" >&2
        FAILURES=$((FAILURES + 1))
    fi
fi

printf '\n== M3-04 wall-clipping unit test build ==\n'
run_build --check --wall-clipping-test
CHECKS=$((CHECKS + 1))
if [ "${LAST_STATUS}" -eq 0 ]; then
    printf 'PASS: M3-04 wall-clipping unit test syntax check exits with 0\n'
else
    printf 'FAIL: M3-04 wall-clipping unit test syntax check exits with %s\n' "${LAST_STATUS}" >&2
    FAILURES=$((FAILURES + 1))
    printf 'Aborting: M3-04 wall-clipping unit test syntax check failed.\n' >&2
    exit 1
fi

run_build --wall-clipping-test
CHECKS=$((CHECKS + 1))
if [ "${LAST_STATUS}" -eq 0 ]; then
    printf 'PASS: M3-04 wall-clipping unit test build exits with 0\n'
else
    printf 'FAIL: M3-04 wall-clipping unit test build exits with %s\n' "${LAST_STATUS}" >&2
    FAILURES=$((FAILURES + 1))
    printf 'Aborting: M3-04 wall-clipping unit test build failed.\n' >&2
    exit 1
fi

CHECKS=$((CHECKS + 1))
if [ -f "${WALL_CLIPPING_TEST_BIN}" ]; then
    printf 'PASS: M3-04 wall-clipping unit test output exists: %s\n' "${WALL_CLIPPING_TEST_BIN}"
else
    printf 'FAIL: M3-04 wall-clipping unit test output missing: %s\n' "${WALL_CLIPPING_TEST_BIN}" >&2
    FAILURES=$((FAILURES + 1))
    printf 'Aborting: M3-04 wall-clipping unit test output missing.\n' >&2
    exit 1
fi

printf '\n== M3-04 wall-clipping unit tests (WC01-WC52) ==\n'
wall_clipping_unit_output="$("${WALL_CLIPPING_TEST_BIN}" 2>&1)"
wall_clipping_unit_status=$?
CHECKS=$((CHECKS + 1))
if [ "${wall_clipping_unit_status}" -eq 0 ]; then
    printf 'PASS: synthetic M3-04 wall-clipping unit tests exit with 0\n'
else
    printf 'FAIL: synthetic M3-04 wall-clipping unit tests exit with %s\n' "${wall_clipping_unit_status}" >&2
    FAILURES=$((FAILURES + 1))
fi
CHECKS=$((CHECKS + 1))
if printf '%s\n' "${wall_clipping_unit_output}" | grep -Eq -- '^Cases: 52, assertions: 474, failures: 0$'; then
    printf 'PASS: M3-04 WC01-WC52 runs 52 cases/474 assertions/0 failures\n'
else
    printf 'FAIL: M3-04 WC01-WC52 case/assertion totals differ\n%s\n' "${wall_clipping_unit_output}" >&2
    FAILURES=$((FAILURES + 1))
fi

printf '\n== M3-04 synthetic wall-clipping integration test build ==\n'
run_build --check --wall-clipping-integration-test
CHECKS=$((CHECKS + 1))
if [ "${LAST_STATUS}" -eq 0 ]; then
    printf 'PASS: M3-04 wall-clipping integration test syntax check exits with 0\n'
else
    printf 'FAIL: M3-04 wall-clipping integration test syntax check exits with %s\n' "${LAST_STATUS}" >&2
    FAILURES=$((FAILURES + 1))
    printf 'Aborting: M3-04 wall-clipping integration test syntax check failed.\n' >&2
    exit 1
fi

run_build --wall-clipping-integration-test
CHECKS=$((CHECKS + 1))
if [ "${LAST_STATUS}" -eq 0 ]; then
    printf 'PASS: M3-04 wall-clipping integration test build exits with 0\n'
else
    printf 'FAIL: M3-04 wall-clipping integration test build exits with %s\n' "${LAST_STATUS}" >&2
    FAILURES=$((FAILURES + 1))
    printf 'Aborting: M3-04 wall-clipping integration test build failed.\n' >&2
    exit 1
fi

CHECKS=$((CHECKS + 1))
if [ -f "${WALL_CLIPPING_INTEGRATION_TEST_BIN}" ]; then
    printf 'PASS: M3-04 synthetic wall-clipping integration test output exists: %s\n' "${WALL_CLIPPING_INTEGRATION_TEST_BIN}"
else
    printf 'FAIL: M3-04 synthetic wall-clipping integration test output missing: %s\n' "${WALL_CLIPPING_INTEGRATION_TEST_BIN}" >&2
    FAILURES=$((FAILURES + 1))
    printf 'Aborting: M3-04 synthetic wall-clipping integration test output missing.\n' >&2
    exit 1
fi

printf '\n== M3-04 synthetic wall-clipping integration tests (I01-I03) ==\n'
wall_clipping_integration_output="$("${WALL_CLIPPING_INTEGRATION_TEST_BIN}" 2>&1)"
wall_clipping_integration_status=$?
CHECKS=$((CHECKS + 1))
if [ "${wall_clipping_integration_status}" -eq 0 ]; then
    printf 'PASS: synthetic M3-04 wall-clipping integration tests exit with 0\n'
else
    printf 'FAIL: synthetic M3-04 wall-clipping integration tests exit with %s\n' "${wall_clipping_integration_status}" >&2
    FAILURES=$((FAILURES + 1))
fi
CHECKS=$((CHECKS + 1))
if printf '%s\n' "${wall_clipping_integration_output}" | grep -Eq -- '^Cases: 3, assertions: 115, failures: 0$'; then
    printf 'PASS: M3-04 I01-I03 runs 3 cases/115 assertions/0 failures\n'
else
    printf 'FAIL: M3-04 I01-I03 case/assertion totals differ\n%s\n' "${wall_clipping_integration_output}" >&2
    FAILURES=$((FAILURES + 1))
fi

printf '\n== M3-04 optional IWAD wall-clipping test build ==\n'
run_build --check --wall-clipping-iwad-test
CHECKS=$((CHECKS + 1))
if [ "${LAST_STATUS}" -eq 0 ]; then
    printf 'PASS: M3-04 optional IWAD wall-clipping test syntax check exits with 0\n'
else
    printf 'FAIL: M3-04 optional IWAD wall-clipping test syntax check exits with %s\n' "${LAST_STATUS}" >&2
    FAILURES=$((FAILURES + 1))
    printf 'Aborting: M3-04 optional IWAD wall-clipping test syntax check failed.\n' >&2
    exit 1
fi

run_build --wall-clipping-iwad-test
CHECKS=$((CHECKS + 1))
if [ "${LAST_STATUS}" -eq 0 ]; then
    printf 'PASS: M3-04 optional IWAD wall-clipping test build exits with 0\n'
else
    printf 'FAIL: M3-04 optional IWAD wall-clipping test build exits with %s\n' "${LAST_STATUS}" >&2
    FAILURES=$((FAILURES + 1))
    printf 'Aborting: M3-04 optional IWAD wall-clipping test build failed.\n' >&2
    exit 1
fi

CHECKS=$((CHECKS + 1))
if [ -f "${WALL_CLIPPING_IWAD_TEST_BIN}" ]; then
    printf 'PASS: M3-04 optional IWAD wall-clipping test output exists: %s\n' "${WALL_CLIPPING_IWAD_TEST_BIN}"
else
    printf 'FAIL: M3-04 optional IWAD wall-clipping test output missing: %s\n' "${WALL_CLIPPING_IWAD_TEST_BIN}" >&2
    FAILURES=$((FAILURES + 1))
    printf 'Aborting: M3-04 optional IWAD wall-clipping test output missing.\n' >&2
    exit 1
fi

printf '\n== M3-04 optional IWAD wall-clipping tests ==\n'
if [ -z "${IWAD_PATH}" ]; then
    wall_clipping_iwad_output="$("${WALL_CLIPPING_IWAD_TEST_BIN}" 2>&1)"
    wall_clipping_iwad_status=$?
    CHECKS=$((CHECKS + 1))
    if [ "${wall_clipping_iwad_status}" -eq 0 ]; then
        printf 'PASS: optional IWAD wall-clipping tests exit with 0 without a WAD path\n'
    else
        printf 'FAIL: optional IWAD wall-clipping tests exit with %s\n' "${wall_clipping_iwad_status}" >&2
        FAILURES=$((FAILURES + 1))
    fi
    CHECKS=$((CHECKS + 1))
    if printf '%s\n' "${wall_clipping_iwad_output}" | grep -Eq -- 'NOT RUN'; then
        printf 'PASS: optional IWAD wall-clipping tests report NOT RUN without a path\n'
    else
        printf 'FAIL: optional IWAD wall-clipping tests did not report NOT RUN\n%s\n' "${wall_clipping_iwad_output}" >&2
        FAILURES=$((FAILURES + 1))
    fi
else
    CHECKS=$((CHECKS + 1))
    if [ -f "${IWAD_PATH}" ]; then
        printf 'PASS: explicit owner IWAD path exists\n'
    else
        printf 'FAIL: explicit owner IWAD path does not exist\n' >&2
        FAILURES=$((FAILURES + 1))
    fi
    wall_clipping_iwad_output="$("${WALL_CLIPPING_IWAD_TEST_BIN}" "${IWAD_PATH}" 2>&1)"
    wall_clipping_iwad_status=$?
    CHECKS=$((CHECKS + 1))
    if [ "${wall_clipping_iwad_status}" -eq 0 ]; then
        printf 'PASS: optional IWAD wall-clipping E1M1/E1M2/E4M1 integration exits with 0\n'
    else
        printf 'FAIL: optional IWAD wall-clipping integration exits with %s\n' "${wall_clipping_iwad_status}" >&2
        FAILURES=$((FAILURES + 1))
    fi
    CHECKS=$((CHECKS + 1))
    if printf '%s\n' "${wall_clipping_iwad_output}" | grep -Eq -- '^RESULT: PASS'; then
        printf 'PASS: optional IWAD wall-clipping integration reports PASS\n'
    else
        printf 'FAIL: optional IWAD wall-clipping integration did not report PASS\n%s\n' "${wall_clipping_iwad_output}" >&2
        FAILURES=$((FAILURES + 1))
    fi
    CHECKS=$((CHECKS + 1))
    if printf '%s\n' "${wall_clipping_iwad_output}" | grep -q -- 'E1M1: cull-free 238 nodes'; then
        printf 'PASS: optional IWAD wall-clipping integration actually measured E1M1\n'
    else
        printf 'FAIL: optional IWAD wall-clipping E1M1 measurement missing\n%s\n' "${wall_clipping_iwad_output}" >&2
        FAILURES=$((FAILURES + 1))
    fi
    CHECKS=$((CHECKS + 1))
    if printf '%s\n' "${wall_clipping_iwad_output}" | grep -q -- 'E1M2: cull-free 447 nodes'; then
        printf 'PASS: optional IWAD wall-clipping integration actually measured E1M2\n'
    else
        printf 'FAIL: optional IWAD wall-clipping E1M2 measurement missing\n%s\n' "${wall_clipping_iwad_output}" >&2
        FAILURES=$((FAILURES + 1))
    fi
    CHECKS=$((CHECKS + 1))
    if printf '%s\n' "${wall_clipping_iwad_output}" | grep -q -- 'E4M1: cull-free 195 nodes'; then
        printf 'PASS: optional IWAD wall-clipping integration actually measured E4M1\n'
    else
        printf 'FAIL: optional IWAD wall-clipping E4M1 measurement missing\n%s\n' "${wall_clipping_iwad_output}" >&2
        FAILURES=$((FAILURES + 1))
    fi
    CHECKS=$((CHECKS + 1))
    if printf '%s\n' "${wall_clipping_iwad_output}" | grep -q -- 'match decoded seg/line/side/sector identity'; then
        printf 'PASS: optional IWAD wall-clipping spans were source-identity audited\n'
    else
        printf 'FAIL: optional IWAD wall-clipping source-identity audit line missing\n%s\n' "${wall_clipping_iwad_output}" >&2
        FAILURES=$((FAILURES + 1))
    fi
    CHECKS=$((CHECKS + 1))
    if printf '%s\n' "${wall_clipping_iwad_output}" | grep -Eq -- 'owner IWAD remains unchanged'; then
        printf 'PASS: owner IWAD read-only size/MD5 unchanged\n'
    else
        printf 'FAIL: owner IWAD unchanged verification missing\n%s\n' "${wall_clipping_iwad_output}" >&2
        FAILURES=$((FAILURES + 1))
    fi
fi

printf '\n== M2 end-to-end integration test build ==\n'
run_build --check --integration-test
CHECKS=$((CHECKS + 1))
if [ "${LAST_STATUS}" -eq 0 ]; then
    printf 'PASS: M2 integration test syntax check exits with 0\n'
else
    printf 'FAIL: M2 integration test syntax check exits with %s\n' "${LAST_STATUS}" >&2
    FAILURES=$((FAILURES + 1))
    printf 'Aborting: M2 integration test syntax check failed.\n' >&2
    exit 1
fi

run_build --integration-test
CHECKS=$((CHECKS + 1))
if [ "${LAST_STATUS}" -eq 0 ]; then
    printf 'PASS: M2 integration test build exits with 0\n'
else
    printf 'FAIL: M2 integration test build exits with %s\n' "${LAST_STATUS}" >&2
    FAILURES=$((FAILURES + 1))
    printf 'Aborting: M2 integration test build failed.\n' >&2
    exit 1
fi

CHECKS=$((CHECKS + 1))
if [ -f "${INTEGRATION_TEST_BIN}" ]; then
    printf 'PASS: M2 integration test output exists: %s\n' "${INTEGRATION_TEST_BIN}"
else
    printf 'FAIL: M2 integration test output missing: %s\n' "${INTEGRATION_TEST_BIN}" >&2
    FAILURES=$((FAILURES + 1))
    printf 'Aborting: M2 integration test output missing.\n' >&2
    exit 1
fi

printf '\n== M2 end-to-end integration tests ==\n'
if [ -n "${IWAD_PATH}" ] && [ -f "${IWAD_PATH}" ]; then
    "${INTEGRATION_TEST_BIN}" "${IWAD_PATH}"
else
    "${INTEGRATION_TEST_BIN}"
fi
integration_status=$?
CHECKS=$((CHECKS + 1))
if [ "${integration_status}" -eq 0 ]; then
    printf 'PASS: M2 integration tests (synthetic or owner-I04 mode) exit with 0\n'
else
    printf 'FAIL: M2 integration tests exit with %s\n' "${integration_status}" >&2
    FAILURES=$((FAILURES + 1))
fi

printf '\n== M3-05 wall projection unit test build ==\n'
run_build --check --wall-projection-test
CHECKS=$((CHECKS + 1))
if [ "${LAST_STATUS}" -eq 0 ]; then
    printf 'PASS: M3-05 wall projection unit test syntax check exits with 0\n'
else
    printf 'FAIL: M3-05 wall projection unit test syntax check exits with %s\n' "${LAST_STATUS}" >&2
    FAILURES=$((FAILURES + 1))
    printf 'Aborting: M3-05 wall projection unit test syntax check failed.\n' >&2
    exit 1
fi

run_build --wall-projection-test
CHECKS=$((CHECKS + 1))
if [ "${LAST_STATUS}" -eq 0 ]; then
    printf 'PASS: M3-05 wall projection unit test build exits with 0\n'
else
    printf 'FAIL: M3-05 wall projection unit test build exits with %s\n' "${LAST_STATUS}" >&2
    FAILURES=$((FAILURES + 1))
    printf 'Aborting: M3-05 wall projection unit test build failed.\n' >&2
    exit 1
fi

CHECKS=$((CHECKS + 1))
if [ -f "${WALL_PROJECTION_TEST_BIN}" ]; then
    printf 'PASS: M3-05 wall projection unit test output exists: %s\n' "${WALL_PROJECTION_TEST_BIN}"
else
    printf 'FAIL: M3-05 wall projection unit test output missing: %s\n' "${WALL_PROJECTION_TEST_BIN}" >&2
    FAILURES=$((FAILURES + 1))
    printf 'Aborting: M3-05 wall projection unit test output missing.\n' >&2
    exit 1
fi

printf '\n== M3-05 wall projection unit tests (WP01-WP56) ==\n'
wall_projection_unit_output="$("${WALL_PROJECTION_TEST_BIN}" 2>&1)"
wall_projection_unit_status=$?
CHECKS=$((CHECKS + 1))
if [ "${wall_projection_unit_status}" -eq 0 ]; then
    printf 'PASS: synthetic M3-05 wall projection unit tests exit with 0\n'
else
    printf 'FAIL: synthetic M3-05 wall projection unit tests exit with %s\n' "${wall_projection_unit_status}" >&2
    FAILURES=$((FAILURES + 1))
fi
CHECKS=$((CHECKS + 1))
if printf '%s\n' "${wall_projection_unit_output}" | grep -q -- 'Cases: 56, assertions: 738, failures: 0'; then
    printf 'PASS: M3-05 WP01-WP56 runs 56 cases/738 assertions/0 failures\n'
else
    printf 'FAIL: M3-05 WP01-WP56 case/assertion totals differ\n%s\n' "${wall_projection_unit_output}" >&2
    FAILURES=$((FAILURES + 1))
fi

printf '\n== M3-05 synthetic wall-render integration test build ==\n'
run_build --check --wall-render-integration-test
CHECKS=$((CHECKS + 1))
if [ "${LAST_STATUS}" -eq 0 ]; then
    printf 'PASS: M3-05 synthetic wall-render integration test syntax check exits with 0\n'
else
    printf 'FAIL: M3-05 synthetic wall-render integration test syntax check exits with %s\n' "${LAST_STATUS}" >&2
    FAILURES=$((FAILURES + 1))
    printf 'Aborting: M3-05 synthetic wall-render integration test syntax check failed.\n' >&2
    exit 1
fi

run_build --wall-render-integration-test
CHECKS=$((CHECKS + 1))
if [ "${LAST_STATUS}" -eq 0 ]; then
    printf 'PASS: M3-05 synthetic wall-render integration test build exits with 0\n'
else
    printf 'FAIL: M3-05 synthetic wall-render integration test build exits with %s\n' "${LAST_STATUS}" >&2
    FAILURES=$((FAILURES + 1))
    printf 'Aborting: M3-05 synthetic wall-render integration test build failed.\n' >&2
    exit 1
fi

CHECKS=$((CHECKS + 1))
if [ -f "${WALL_RENDER_INTEGRATION_TEST_BIN}" ]; then
    printf 'PASS: M3-05 synthetic wall-render test output exists: %s\n' "${WALL_RENDER_INTEGRATION_TEST_BIN}"
else
    printf 'FAIL: M3-05 synthetic wall-render test output missing: %s\n' "${WALL_RENDER_INTEGRATION_TEST_BIN}" >&2
    FAILURES=$((FAILURES + 1))
    printf 'Aborting: M3-05 synthetic wall-render test output missing.\n' >&2
    exit 1
fi

printf '\n== M3-05 synthetic wall-render integration tests (WI01-WI03) ==\n'
wall_render_integration_output="$("${WALL_RENDER_INTEGRATION_TEST_BIN}" 2>&1)"
wall_render_integration_status=$?
CHECKS=$((CHECKS + 1))
if [ "${wall_render_integration_status}" -eq 0 ]; then
    printf 'PASS: synthetic M3-05 wall-render integration tests exit with 0\n'
else
    printf 'FAIL: synthetic M3-05 wall-render integration tests exit with %s\n' "${wall_render_integration_status}" >&2
    FAILURES=$((FAILURES + 1))
fi
CHECKS=$((CHECKS + 1))
if printf '%s\n' "${wall_render_integration_output}" | grep -q -- 'Cases: 3, assertions: 147, failures: 0'; then
    printf 'PASS: M3-05 WI01-WI03 runs 3 cases/147 assertions/0 failures\n'
else
    printf 'FAIL: M3-05 WI01-WI03 case/assertion totals differ\n%s\n' "${wall_render_integration_output}" >&2
    FAILURES=$((FAILURES + 1))
fi

printf '\n== M3-05 optional IWAD wall-render test build ==\n'
run_build --check --wall-render-iwad-test
CHECKS=$((CHECKS + 1))
if [ "${LAST_STATUS}" -eq 0 ]; then
    printf 'PASS: M3-05 optional IWAD wall-render test syntax check exits with 0\n'
else
    printf 'FAIL: M3-05 optional IWAD wall-render test syntax check exits with %s\n' "${LAST_STATUS}" >&2
    FAILURES=$((FAILURES + 1))
    printf 'Aborting: M3-05 optional IWAD wall-render test syntax check failed.\n' >&2
    exit 1
fi

run_build --wall-render-iwad-test
CHECKS=$((CHECKS + 1))
if [ "${LAST_STATUS}" -eq 0 ]; then
    printf 'PASS: M3-05 optional IWAD wall-render test build exits with 0\n'
else
    printf 'FAIL: M3-05 optional IWAD wall-render test build exits with %s\n' "${LAST_STATUS}" >&2
    FAILURES=$((FAILURES + 1))
    printf 'Aborting: M3-05 optional IWAD wall-render test build failed.\n' >&2
    exit 1
fi

CHECKS=$((CHECKS + 1))
if [ -f "${WALL_RENDER_IWAD_TEST_BIN}" ]; then
    printf 'PASS: M3-05 optional IWAD wall-render test output exists: %s\n' "${WALL_RENDER_IWAD_TEST_BIN}"
else
    printf 'FAIL: M3-05 optional IWAD wall-render test output missing: %s\n' "${WALL_RENDER_IWAD_TEST_BIN}" >&2
    FAILURES=$((FAILURES + 1))
    printf 'Aborting: M3-05 optional IWAD wall-render test output missing.\n' >&2
    exit 1
fi

printf '\n== M3-05 optional IWAD wall-render tests ==\n'
if [ -z "${IWAD_PATH}" ]; then
    wall_render_iwad_output="$("${WALL_RENDER_IWAD_TEST_BIN}" 2>&1)"
    wall_render_iwad_status=$?
    CHECKS=$((CHECKS + 1))
    if [ "${wall_render_iwad_status}" -eq 0 ]; then
        printf 'PASS: optional IWAD wall-render tests exit with 0 without a WAD path\n'
    else
        printf 'FAIL: optional IWAD wall-render tests exit with %s\n' "${wall_render_iwad_status}" >&2
        FAILURES=$((FAILURES + 1))
    fi
    CHECKS=$((CHECKS + 1))
    if printf '%s\n' "${wall_render_iwad_output}" | grep -Eq -- 'NOT RUN'; then
        printf 'PASS: optional IWAD wall-render tests report NOT RUN without a path\n'
    else
        printf 'FAIL: optional IWAD wall-render tests did not report NOT RUN\n%s\n' "${wall_render_iwad_output}" >&2
        FAILURES=$((FAILURES + 1))
    fi
else
    CHECKS=$((CHECKS + 1))
    if [ -f "${IWAD_PATH}" ]; then
        printf 'PASS: explicit owner IWAD path exists\n'
    else
        printf 'FAIL: explicit owner IWAD path does not exist\n' >&2
        FAILURES=$((FAILURES + 1))
    fi
    wall_render_iwad_output="$("${WALL_RENDER_IWAD_TEST_BIN}" "${IWAD_PATH}" 2>&1)"
    wall_render_iwad_status=$?
    CHECKS=$((CHECKS + 1))
    if [ "${wall_render_iwad_status}" -eq 0 ]; then
        printf 'PASS: optional IWAD wall-render E1M1/E1M2/E4M1 frame integration exits with 0\n'
    else
        printf 'FAIL: optional IWAD wall-render integration exits with %s\n' "${wall_render_iwad_status}" >&2
        FAILURES=$((FAILURES + 1))
    fi
    CHECKS=$((CHECKS + 1))
    if printf '%s\n' "${wall_render_iwad_output}" | grep -Eq -- '^RESULT: PASS'; then
        printf 'PASS: optional IWAD wall-render integration reports PASS\n'
    else
        printf 'FAIL: optional IWAD wall-render integration did not report PASS\n%s\n' "${wall_render_iwad_output}" >&2
        FAILURES=$((FAILURES + 1))
    fi
    CHECKS=$((CHECKS + 1))
    if printf '%s\n' "${wall_render_iwad_output}" | grep -q -- 'Cases: 1, assertions: 288, failures: 0'; then
        printf 'PASS: optional IWAD wall-render WI04 runs 1 case/288 assertions/0 failures\n'
    else
        printf 'FAIL: optional IWAD wall-render WI04 case/assertion totals differ\n%s\n' "${wall_render_iwad_output}" >&2
        FAILURES=$((FAILURES + 1))
    fi
    CHECKS=$((CHECKS + 1))
    if printf '%s\n' "${wall_render_iwad_output}" | grep -q -- 'E1M1: frame spans 35'; then
        printf 'PASS: optional IWAD wall-render actually rendered E1M1\n'
    else
        printf 'FAIL: optional IWAD E1M1 frame measurement missing\n%s\n' "${wall_render_iwad_output}" >&2
        FAILURES=$((FAILURES + 1))
    fi
    CHECKS=$((CHECKS + 1))
    if printf '%s\n' "${wall_render_iwad_output}" | grep -q -- 'E1M2: frame spans 54'; then
        printf 'PASS: optional IWAD wall-render actually rendered E1M2\n'
    else
        printf 'FAIL: optional IWAD E1M2 frame measurement missing\n%s\n' "${wall_render_iwad_output}" >&2
        FAILURES=$((FAILURES + 1))
    fi
    CHECKS=$((CHECKS + 1))
    if printf '%s\n' "${wall_render_iwad_output}" | grep -q -- 'E4M1: frame spans 69'; then
        printf 'PASS: optional IWAD wall-render actually rendered E4M1\n'
    else
        printf 'FAIL: optional IWAD E4M1 frame measurement missing\n%s\n' "${wall_render_iwad_output}" >&2
        FAILURES=$((FAILURES + 1))
    fi
    CHECKS=$((CHECKS + 1))
    if printf '%s\n' "${wall_render_iwad_output}" | grep -q -- 'frame FNV-1a64 4A923E4D357C7BD1'; then
        printf 'PASS: optional IWAD E1M1 locked frame hash reproduced\n'
    else
        printf 'FAIL: optional IWAD E1M1 frame hash missing\n%s\n' "${wall_render_iwad_output}" >&2
        FAILURES=$((FAILURES + 1))
    fi
    CHECKS=$((CHECKS + 1))
    if printf '%s\n' "${wall_render_iwad_output}" | grep -q -- 'frame FNV-1a64 0C9627E5C2FD8D35'; then
        printf 'PASS: optional IWAD E1M2 locked frame hash reproduced\n'
    else
        printf 'FAIL: optional IWAD E1M2 frame hash missing\n%s\n' "${wall_render_iwad_output}" >&2
        FAILURES=$((FAILURES + 1))
    fi
    CHECKS=$((CHECKS + 1))
    if printf '%s\n' "${wall_render_iwad_output}" | grep -q -- 'frame FNV-1a64 9AEB8BDD16834359'; then
        printf 'PASS: optional IWAD E4M1 locked frame hash reproduced\n'
    else
        printf 'FAIL: optional IWAD E4M1 frame hash missing\n%s\n' "${wall_render_iwad_output}" >&2
        FAILURES=$((FAILURES + 1))
    fi
    CHECKS=$((CHECKS + 1))
    if printf '%s\n' "${wall_render_iwad_output}" | grep -q -- 'FNV-1a64 spans 74B485154CE29B0B, counters 7ADB45DBF2611B77'; then
        printf 'PASS: optional IWAD E1M1 M3-04 span/counters preserved\n'
    else
        printf 'FAIL: optional IWAD E1M1 M3-04 span/counter preservation line missing\n%s\n' "${wall_render_iwad_output}" >&2
        FAILURES=$((FAILURES + 1))
    fi
    CHECKS=$((CHECKS + 1))
    if printf '%s\n' "${wall_render_iwad_output}" | grep -q -- 'FNV-1a64 spans 8AC0627513C4B619, counters 83CAB0E1049B850A'; then
        printf 'PASS: optional IWAD E1M2 M3-04 span/counters preserved\n'
    else
        printf 'FAIL: optional IWAD E1M2 M3-04 span/counter preservation line missing\n%s\n' "${wall_render_iwad_output}" >&2
        FAILURES=$((FAILURES + 1))
    fi
    CHECKS=$((CHECKS + 1))
    if printf '%s\n' "${wall_render_iwad_output}" | grep -q -- 'FNV-1a64 spans 9FD0B15A0F33197E, counters CCAA2442EB270717'; then
        printf 'PASS: optional IWAD E4M1 M3-04 span/counters preserved\n'
    else
        printf 'FAIL: optional IWAD E4M1 M3-04 span/counter preservation line missing\n%s\n' "${wall_render_iwad_output}" >&2
        FAILURES=$((FAILURES + 1))
    fi
    CHECKS=$((CHECKS + 1))
    if printf '%s\n' "${wall_render_iwad_output}" | grep -Eq -- 'owner IWAD remains unchanged'; then
        printf 'PASS: owner IWAD read-only size/MD5 unchanged\n'
    else
        printf 'FAIL: owner IWAD unchanged verification missing\n%s\n' "${wall_render_iwad_output}" >&2
        FAILURES=$((FAILURES + 1))
    fi
fi

printf '\n== M3-06 textured wall unit test build ==\n'
run_build --check --wall-texture-test
CHECKS=$((CHECKS + 1))
if [ "${LAST_STATUS}" -eq 0 ]; then
    printf 'PASS: M3-06 textured wall unit test syntax check exits with 0\n'
else
    printf 'FAIL: M3-06 textured wall unit test syntax check exits with %s\n' "${LAST_STATUS}" >&2
    FAILURES=$((FAILURES + 1))
    printf 'Aborting: M3-06 textured wall unit test syntax check failed.\n' >&2
    exit 1
fi

run_build --wall-texture-test
CHECKS=$((CHECKS + 1))
if [ "${LAST_STATUS}" -eq 0 ]; then
    printf 'PASS: M3-06 textured wall unit test build exits with 0\n'
else
    printf 'FAIL: M3-06 textured wall unit test build exits with %s\n' "${LAST_STATUS}" >&2
    FAILURES=$((FAILURES + 1))
    printf 'Aborting: M3-06 textured wall unit test build failed.\n' >&2
    exit 1
fi

CHECKS=$((CHECKS + 1))
if [ -f "${WALL_TEXTURE_TEST_BIN}" ]; then
    printf 'PASS: M3-06 textured wall unit test output exists: %s\n' "${WALL_TEXTURE_TEST_BIN}"
else
    printf 'FAIL: M3-06 textured wall unit test output missing: %s\n' "${WALL_TEXTURE_TEST_BIN}" >&2
    FAILURES=$((FAILURES + 1))
    printf 'Aborting: M3-06 textured wall unit test output missing.\n' >&2
    exit 1
fi

printf '\n== M3-06 textured wall unit tests (WT01-WT60) ==\n'
wall_texture_unit_output="$("${WALL_TEXTURE_TEST_BIN}" 2>&1)"
wall_texture_unit_status=$?
CHECKS=$((CHECKS + 1))
if [ "${wall_texture_unit_status}" -eq 0 ]; then
    printf 'PASS: synthetic M3-06 textured wall unit tests exit with 0\n'
else
    printf 'FAIL: synthetic M3-06 textured wall unit tests exit with %s\n' "${wall_texture_unit_status}" >&2
    FAILURES=$((FAILURES + 1))
fi
CHECKS=$((CHECKS + 1))
if printf '%s\n' "${wall_texture_unit_output}" | grep -Eq -- '^RESULT: PASS'; then
    printf 'PASS: M3-06 WT01-WT60 reports PASS\n'
else
    printf 'FAIL: M3-06 textured wall unit suite did not report PASS\n%s\n' "${wall_texture_unit_output}" >&2
    FAILURES=$((FAILURES + 1))
fi
CHECKS=$((CHECKS + 1))
if printf '%s\n' "${wall_texture_unit_output}" | grep -q -- '[WT60]'; then
    printf 'PASS: M3-06 unit suite actually executed WT60\n'
else
    printf 'FAIL: M3-06 WT60 execution marker missing\n%s\n' "${wall_texture_unit_output}" >&2
    FAILURES=$((FAILURES + 1))
fi

printf '\n== M3-06 synthetic textured integration test build ==\n'
run_build --check --wall-texture-integration-test
CHECKS=$((CHECKS + 1))
if [ "${LAST_STATUS}" -eq 0 ]; then
    printf 'PASS: M3-06 synthetic textured integration test syntax check exits with 0\n'
else
    printf 'FAIL: M3-06 synthetic textured integration test syntax check exits with %s\n' "${LAST_STATUS}" >&2
    FAILURES=$((FAILURES + 1))
    printf 'Aborting: M3-06 synthetic textured integration test syntax check failed.\n' >&2
    exit 1
fi

run_build --wall-texture-integration-test
CHECKS=$((CHECKS + 1))
if [ "${LAST_STATUS}" -eq 0 ]; then
    printf 'PASS: M3-06 synthetic textured integration test build exits with 0\n'
else
    printf 'FAIL: M3-06 synthetic textured integration test build exits with %s\n' "${LAST_STATUS}" >&2
    FAILURES=$((FAILURES + 1))
    printf 'Aborting: M3-06 synthetic textured integration test build failed.\n' >&2
    exit 1
fi

CHECKS=$((CHECKS + 1))
if [ -f "${WALL_TEXTURE_INTEGRATION_TEST_BIN}" ]; then
    printf 'PASS: M3-06 synthetic textured integration output exists: %s\n' "${WALL_TEXTURE_INTEGRATION_TEST_BIN}"
else
    printf 'FAIL: M3-06 synthetic textured integration output missing: %s\n' "${WALL_TEXTURE_INTEGRATION_TEST_BIN}" >&2
    FAILURES=$((FAILURES + 1))
    printf 'Aborting: M3-06 synthetic textured integration output missing.\n' >&2
    exit 1
fi

printf '\n== M3-06 synthetic textured integration tests (TI01-TI03) ==\n'
wall_texture_integration_output="$("${WALL_TEXTURE_INTEGRATION_TEST_BIN}" 2>&1)"
wall_texture_integration_status=$?
CHECKS=$((CHECKS + 1))
if [ "${wall_texture_integration_status}" -eq 0 ]; then
    printf 'PASS: synthetic M3-06 textured integration tests exit with 0\n'
else
    printf 'FAIL: synthetic M3-06 textured integration tests exit with %s\n' "${wall_texture_integration_status}" >&2
    FAILURES=$((FAILURES + 1))
fi
CHECKS=$((CHECKS + 1))
if printf '%s\n' "${wall_texture_integration_output}" | grep -Eq -- '^RESULT: PASS'; then
    printf 'PASS: M3-06 TI01-TI03 reports PASS\n'
else
    printf 'FAIL: M3-06 synthetic textured integration did not report PASS\n%s\n' "${wall_texture_integration_output}" >&2
    FAILURES=$((FAILURES + 1))
fi
CHECKS=$((CHECKS + 1))
if printf '%s\n' "${wall_texture_integration_output}" | grep -q -- '[TI03]'; then
    printf 'PASS: M3-06 synthetic textured integration actually executed TI03\n'
else
    printf 'FAIL: M3-06 TI03 execution marker missing\n%s\n' "${wall_texture_integration_output}" >&2
    FAILURES=$((FAILURES + 1))
fi

printf '\n== M3-06 optional IWAD textured integration test build ==\n'
run_build --check --wall-texture-iwad-test
CHECKS=$((CHECKS + 1))
if [ "${LAST_STATUS}" -eq 0 ]; then
    printf 'PASS: M3-06 optional IWAD textured integration syntax check exits with 0\n'
else
    printf 'FAIL: M3-06 optional IWAD textured integration syntax check exits with %s\n' "${LAST_STATUS}" >&2
    FAILURES=$((FAILURES + 1))
    printf 'Aborting: M3-06 optional IWAD textured integration syntax check failed.\n' >&2
    exit 1
fi

run_build --wall-texture-iwad-test
CHECKS=$((CHECKS + 1))
if [ "${LAST_STATUS}" -eq 0 ]; then
    printf 'PASS: M3-06 optional IWAD textured integration build exits with 0\n'
else
    printf 'FAIL: M3-06 optional IWAD textured integration build exits with %s\n' "${LAST_STATUS}" >&2
    FAILURES=$((FAILURES + 1))
    printf 'Aborting: M3-06 optional IWAD textured integration build failed.\n' >&2
    exit 1
fi

CHECKS=$((CHECKS + 1))
if [ -f "${WALL_TEXTURE_IWAD_TEST_BIN}" ]; then
    printf 'PASS: M3-06 optional IWAD textured integration output exists: %s\n' "${WALL_TEXTURE_IWAD_TEST_BIN}"
else
    printf 'FAIL: M3-06 optional IWAD textured integration output missing: %s\n' "${WALL_TEXTURE_IWAD_TEST_BIN}" >&2
    FAILURES=$((FAILURES + 1))
    printf 'Aborting: M3-06 optional IWAD textured integration output missing.\n' >&2
    exit 1
fi

printf '\n== M3-06 optional IWAD textured integration tests (TI04) ==\n'
if [ -z "${IWAD_PATH}" ]; then
    wall_texture_iwad_output="$("${WALL_TEXTURE_IWAD_TEST_BIN}" 2>&1)"
    wall_texture_iwad_status=$?
    CHECKS=$((CHECKS + 1))
    if [ "${wall_texture_iwad_status}" -eq 0 ]; then
        printf 'PASS: optional M3-06 IWAD textured tests exit with 0 without a WAD path\n'
    else
        printf 'FAIL: optional M3-06 IWAD textured tests exit with %s\n' "${wall_texture_iwad_status}" >&2
        FAILURES=$((FAILURES + 1))
    fi
    CHECKS=$((CHECKS + 1))
    if printf '%s\n' "${wall_texture_iwad_output}" | grep -q -- 'NOT RUN'; then
        printf 'PASS: optional M3-06 IWAD textured tests report NOT RUN without a path\n'
    else
        printf 'FAIL: optional M3-06 IWAD textured tests did not report NOT RUN\n%s\n' "${wall_texture_iwad_output}" >&2
        FAILURES=$((FAILURES + 1))
    fi
else
    CHECKS=$((CHECKS + 1))
    if [ -f "${IWAD_PATH}" ]; then
        printf 'PASS: explicit owner IWAD path exists for M3-06\n'
    else
        printf 'FAIL: explicit owner IWAD path does not exist for M3-06\n' >&2
        FAILURES=$((FAILURES + 1))
    fi
    wall_texture_iwad_output="$("${WALL_TEXTURE_IWAD_TEST_BIN}" "${IWAD_PATH}" 2>&1)"
    wall_texture_iwad_status=$?
    CHECKS=$((CHECKS + 1))
    if [ "${wall_texture_iwad_status}" -eq 0 ]; then
        printf 'PASS: optional M3-06 IWAD textured integration exits with 0\n'
    else
        printf 'FAIL: optional M3-06 IWAD textured integration exits with %s\n' "${wall_texture_iwad_status}" >&2
        FAILURES=$((FAILURES + 1))
    fi
    CHECKS=$((CHECKS + 1))
    if printf '%s\n' "${wall_texture_iwad_output}" | grep -Eq -- '^RESULT: PASS'; then
        printf 'PASS: optional M3-06 IWAD textured integration reports PASS\n'
    else
        printf 'FAIL: optional M3-06 IWAD textured integration did not report PASS\n%s\n' "${wall_texture_iwad_output}" >&2
        FAILURES=$((FAILURES + 1))
    fi
    for map_name in E1M1 E1M2 E4M1; do
        CHECKS=$((CHECKS + 1))
        if printf '%s\n' "${wall_texture_iwad_output}" |
            grep -q -- "${map_name} transactional textured frame"; then
            printf 'PASS: optional M3-06 actually rendered %s textured frame\n' "${map_name}"
        else
            printf 'FAIL: optional M3-06 %s textured frame measurement missing\n%s\n' "${map_name}" "${wall_texture_iwad_output}" >&2
            FAILURES=$((FAILURES + 1))
        fi
    done
    for hash in 4A923E4D357C7BD1 0C9627E5C2FD8D35 9AEB8BDD16834359; do
        CHECKS=$((CHECKS + 1))
        if printf '%s\n' "${wall_texture_iwad_output}" | grep -q -- "${hash}"; then
            printf 'PASS: optional M3-06 M3-05 debug hash %s preserved\n' "${hash}"
        else
            printf 'FAIL: optional M3-06 M3-05 debug hash %s missing\n%s\n' "${hash}" "${wall_texture_iwad_output}" >&2
            FAILURES=$((FAILURES + 1))
        fi
    done
    for fingerprint in 74B485154CE29B0B 7ADB45DBF2611B77 8AC0627513C4B619 83CAB0E1049B850A 9FD0B15A0F33197E CCAA2442EB270717; do
        CHECKS=$((CHECKS + 1))
        if printf '%s\n' "${wall_texture_iwad_output}" | grep -q -- "${fingerprint}"; then
            printf 'PASS: optional M3-06 M3-04 fingerprint %s preserved\n' "${fingerprint}"
        else
            printf 'FAIL: optional M3-06 M3-04 fingerprint %s missing\n%s\n' "${fingerprint}" "${wall_texture_iwad_output}" >&2
            FAILURES=$((FAILURES + 1))
        fi
    done
    CHECKS=$((CHECKS + 1))
    if printf '%s\n' "${wall_texture_iwad_output}" | grep -q -- 'repeat full 64,000-byte textured frame byte-for-byte identical'; then
        printf 'PASS: optional M3-06 textured frames repeat byte-for-byte\n'
    else
        printf 'FAIL: optional M3-06 textured repeat measurement missing\n%s\n' "${wall_texture_iwad_output}" >&2
        FAILURES=$((FAILURES + 1))
    fi
    CHECKS=$((CHECKS + 1))
    if printf '%s\n' "${wall_texture_iwad_output}" | grep -Eq -- 'owner IWAD remains unchanged'; then
        printf 'PASS: optional M3-06 owner IWAD read-only unchanged\n'
    else
        printf 'FAIL: optional M3-06 owner IWAD unchanged verification missing\n%s\n' "${wall_texture_iwad_output}" >&2
        FAILURES=$((FAILURES + 1))
    fi
fi

printf '\n== M3-07 synthetic release integration test build ==\n'
run_build --check --m3-release-test
CHECKS=$((CHECKS + 1))
if [ "${LAST_STATUS}" -eq 0 ]; then
    printf 'PASS: M3-07 synthetic release test syntax check exits with 0\n'
else
    printf 'FAIL: M3-07 synthetic release test syntax check exits with %s\n' "${LAST_STATUS}" >&2
    FAILURES=$((FAILURES + 1))
    printf 'Aborting: M3-07 synthetic release test syntax check failed.\n' >&2
    exit 1
fi

run_build --m3-release-test
CHECKS=$((CHECKS + 1))
if [ "${LAST_STATUS}" -eq 0 ]; then
    printf 'PASS: M3-07 synthetic release test build exits with 0\n'
else
    printf 'FAIL: M3-07 synthetic release test build exits with %s\n' "${LAST_STATUS}" >&2
    FAILURES=$((FAILURES + 1))
    printf 'Aborting: M3-07 synthetic release test build failed.\n' >&2
    exit 1
fi

CHECKS=$((CHECKS + 1))
if [ -f "${M3_RELEASE_TEST_BIN}" ]; then
    printf 'PASS: M3-07 synthetic release test output exists: %s\n' "${M3_RELEASE_TEST_BIN}"
else
    printf 'FAIL: M3-07 synthetic release test output missing: %s\n' "${M3_RELEASE_TEST_BIN}" >&2
    FAILURES=$((FAILURES + 1))
    printf 'Aborting: M3-07 synthetic release test output missing.\n' >&2
    exit 1
fi

printf '\n== M3-07 synthetic release integration tests (MR01-MR36, RI01-RI03) ==\n'
m3_release_output="$("${M3_RELEASE_TEST_BIN}" 2>&1)"
m3_release_status=$?
CHECKS=$((CHECKS + 1))
if [ "${m3_release_status}" -eq 0 ]; then
    printf 'PASS: synthetic M3-07 release integration tests exit with 0\n'
else
    printf 'FAIL: synthetic M3-07 release integration tests exit with %s\n' "${m3_release_status}" >&2
    FAILURES=$((FAILURES + 1))
fi
CHECKS=$((CHECKS + 1))
if printf '%s\n' "${m3_release_output}" | grep -Eq -- '^RESULT: PASS'; then
    printf 'PASS: M3-07 synthetic release integration reports PASS\n'
else
    printf 'FAIL: M3-07 synthetic release integration did not report PASS\n%s\n' "${m3_release_output}" >&2
    FAILURES=$((FAILURES + 1))
fi
CHECKS=$((CHECKS + 1))
if printf '%s\n' "${m3_release_output}" | grep -q -- 'Cases: 39, assertions: 444, failures: 0'; then
    printf 'PASS: M3-07 runs 39 cases/444 assertions/0 failures\n'
else
    printf 'FAIL: M3-07 synthetic release case/assertion totals differ\n%s\n' "${m3_release_output}" >&2
    FAILURES=$((FAILURES + 1))
fi
for marker in '[MR36]' '[RI01]' '[RI03]'; do
    CHECKS=$((CHECKS + 1))
    if printf '%s\n' "${m3_release_output}" | grep -q -- "${marker}"; then
        printf 'PASS: M3-07 synthetic suite actually executed %s\n' "${marker}"
    else
        printf 'FAIL: M3-07 synthetic release execution marker %s missing\n%s\n' "${marker}" "${m3_release_output}" >&2
        FAILURES=$((FAILURES + 1))
    fi
done

printf '\n== M3-07 optional IWAD release integration test build ==\n'
run_build --check --m3-release-iwad-test
CHECKS=$((CHECKS + 1))
if [ "${LAST_STATUS}" -eq 0 ]; then
    printf 'PASS: M3-07 optional IWAD release test syntax check exits with 0\n'
else
    printf 'FAIL: M3-07 optional IWAD release test syntax check exits with %s\n' "${LAST_STATUS}" >&2
    FAILURES=$((FAILURES + 1))
    printf 'Aborting: M3-07 optional IWAD release test syntax check failed.\n' >&2
    exit 1
fi

run_build --m3-release-iwad-test
CHECKS=$((CHECKS + 1))
if [ "${LAST_STATUS}" -eq 0 ]; then
    printf 'PASS: M3-07 optional IWAD release test build exits with 0\n'
else
    printf 'FAIL: M3-07 optional IWAD release test build exits with %s\n' "${LAST_STATUS}" >&2
    FAILURES=$((FAILURES + 1))
    printf 'Aborting: M3-07 optional IWAD release test build failed.\n' >&2
    exit 1
fi

CHECKS=$((CHECKS + 1))
if [ -f "${M3_RELEASE_IWAD_TEST_BIN}" ]; then
    printf 'PASS: M3-07 optional IWAD release test output exists: %s\n' "${M3_RELEASE_IWAD_TEST_BIN}"
else
    printf 'FAIL: M3-07 optional IWAD release test output missing: %s\n' "${M3_RELEASE_IWAD_TEST_BIN}" >&2
    FAILURES=$((FAILURES + 1))
    printf 'Aborting: M3-07 optional IWAD release test output missing.\n' >&2
    exit 1
fi

printf '\n== M3-07 optional IWAD release integration tests (RI04) ==\n'
if [ -z "${IWAD_PATH}" ]; then
    m3_release_iwad_output="$("${M3_RELEASE_IWAD_TEST_BIN}" 2>&1)"
    m3_release_iwad_status=$?
    CHECKS=$((CHECKS + 1))
    if [ "${m3_release_iwad_status}" -eq 0 ]; then
        printf 'PASS: optional M3-07 RI04 tests exit with 0 without a WAD path\n'
    else
        printf 'FAIL: optional M3-07 RI04 tests exit with %s\n' "${m3_release_iwad_status}" >&2
        FAILURES=$((FAILURES + 1))
    fi
    CHECKS=$((CHECKS + 1))
    if printf '%s\n' "${m3_release_iwad_output}" | grep -q -- 'NOT RUN'; then
        printf 'PASS: optional M3-07 RI04 tests report NOT RUN without a path\n'
    else
        printf 'FAIL: optional M3-07 RI04 tests did not report NOT RUN\n%s\n' "${m3_release_iwad_output}" >&2
        FAILURES=$((FAILURES + 1))
    fi
    CHECKS=$((CHECKS + 1))
    if printf '%s\n' "${m3_release_iwad_output}" | grep -q -- 'Cases: 0, assertions: 0, failures: 0'; then
        printf 'PASS: optional M3-07 RI04 no-argument mode is clean\n'
    else
        printf 'FAIL: optional M3-07 RI04 no-argument totals differ\n%s\n' "${m3_release_iwad_output}" >&2
        FAILURES=$((FAILURES + 1))
    fi
else
    CHECKS=$((CHECKS + 1))
    if [ -f "${IWAD_PATH}" ]; then
        printf 'PASS: explicit owner IWAD path exists for M3-07\n'
    else
        printf 'FAIL: explicit owner IWAD path does not exist for M3-07\n' >&2
        FAILURES=$((FAILURES + 1))
    fi
    m3_release_iwad_output="$("${M3_RELEASE_IWAD_TEST_BIN}" "${IWAD_PATH}" 2>&1)"
    m3_release_iwad_status=$?
    CHECKS=$((CHECKS + 1))
    if [ "${m3_release_iwad_status}" -eq 0 ]; then
        printf 'PASS: optional M3-07 RI04 E1M1/E1M2/E4M1 integration exits with 0\n'
    else
        printf 'FAIL: optional M3-07 RI04 integration exits with %s\n' "${m3_release_iwad_status}" >&2
        FAILURES=$((FAILURES + 1))
    fi
    CHECKS=$((CHECKS + 1))
    if printf '%s\n' "${m3_release_iwad_output}" | grep -Eq -- '^RESULT: PASS'; then
        printf 'PASS: optional M3-07 RI04 reports PASS\n'
    else
        printf 'FAIL: optional M3-07 RI04 did not report PASS\n%s\n' "${m3_release_iwad_output}" >&2
        FAILURES=$((FAILURES + 1))
    fi
    CHECKS=$((CHECKS + 1))
    if printf '%s\n' "${m3_release_iwad_output}" | grep -q -- 'Cases: 1, assertions: 149, failures: 0'; then
        printf 'PASS: M3-07 RI04 runs 1 case/149 assertions/0 failures\n'
    else
        printf 'FAIL: M3-07 RI04 case/assertion totals differ\n%s\n' "${m3_release_iwad_output}" >&2
        FAILURES=$((FAILURES + 1))
    fi
    CHECKS=$((CHECKS + 1))
    if printf '%s\n' "${m3_release_iwad_output}" |
        grep -q -- 'known Ultimate Doom 1.9ud local identity 12408292 bytes/MD5 observed'; then
        printf 'PASS: M3-07 RI04 observed the known owner IWAD identity\n'
    else
        printf 'FAIL: M3-07 RI04 known IWAD identity observation missing\n%s\n' "${m3_release_iwad_output}" >&2
        FAILURES=$((FAILURES + 1))
    fi
    for map_name in E1M1 E1M2 E4M1; do
        CHECKS=$((CHECKS + 1))
        if printf '%s\n' "${m3_release_iwad_output}" |
            grep -q -- "${map_name} transactional textured frame"; then
            printf 'PASS: optional M3-07 actually rendered %s textured frame\n' "${map_name}"
        else
            printf 'FAIL: optional M3-07 %s textured frame measurement missing\n%s\n' "${map_name}" "${m3_release_iwad_output}" >&2
            FAILURES=$((FAILURES + 1))
        fi
    done
    CHECKS=$((CHECKS + 1))
    if printf '%s\n' "${m3_release_iwad_output}" | grep -q -- 'E1M1 observed textured hash (NOT LOCKED): 183BA53FCECECBC8'; then
        printf 'PASS: M3-07 E1M1 observed textured hash remains 183BA53FCECECBC8\n'
    else
        printf 'FAIL: M3-07 E1M1 observed textured hash changed or missing\n%s\n' "${m3_release_iwad_output}" >&2
        FAILURES=$((FAILURES + 1))
    fi
    CHECKS=$((CHECKS + 1))
    if printf '%s\n' "${m3_release_iwad_output}" | grep -q -- 'E1M2 observed textured hash (NOT LOCKED): 835A0339A38B190E'; then
        printf 'PASS: M3-07 E1M2 observed textured hash remains 835A0339A38B190E\n'
    else
        printf 'FAIL: M3-07 E1M2 observed textured hash changed or missing\n%s\n' "${m3_release_iwad_output}" >&2
        FAILURES=$((FAILURES + 1))
    fi
    CHECKS=$((CHECKS + 1))
    if printf '%s\n' "${m3_release_iwad_output}" | grep -q -- 'E4M1 observed textured hash (NOT LOCKED): 03B5C8CFA517FC7E'; then
        printf 'PASS: M3-07 E4M1 observed textured hash remains 03B5C8CFA517FC7E\n'
    else
        printf 'FAIL: M3-07 E4M1 observed textured hash changed or missing\n%s\n' "${m3_release_iwad_output}" >&2
        FAILURES=$((FAILURES + 1))
    fi
    CHECKS=$((CHECKS + 1))
    if printf '%s\n' "${m3_release_iwad_output}" |
        grep -q -- 'E1M1 independent raw-PATCH composition equals production for 6 bounded textures (0 pixel/mask/mask-width mismatch)'; then
        printf 'PASS: M3-07 E1M1 independent raw composition sampled six textures with zero mismatch\n'
    else
        printf 'FAIL: M3-07 E1M1 independent raw composition measurement missing\n%s\n' "${m3_release_iwad_output}" >&2
        FAILURES=$((FAILURES + 1))
    fi
    CHECKS=$((CHECKS + 1))
    if printf '%s\n' "${m3_release_iwad_output}" |
        grep -q -- 'E1M2 independent raw-PATCH composition equals production for 6 bounded textures (0 pixel/mask/mask-width mismatch)'; then
        printf 'PASS: M3-07 E1M2 independent raw composition sampled six textures with zero mismatch\n'
    else
        printf 'FAIL: M3-07 E1M2 independent raw composition measurement missing\n%s\n' "${m3_release_iwad_output}" >&2
        FAILURES=$((FAILURES + 1))
    fi
    CHECKS=$((CHECKS + 1))
    if printf '%s\n' "${m3_release_iwad_output}" |
        grep -q -- 'E4M1 independent raw-PATCH composition equals production for 4 bounded textures (0 pixel/mask/mask-width mismatch)'; then
        printf 'PASS: M3-07 E4M1 independent raw composition sampled four textures with zero mismatch\n'
    else
        printf 'FAIL: M3-07 E4M1 independent raw composition measurement missing\n%s\n' "${m3_release_iwad_output}" >&2
        FAILURES=$((FAILURES + 1))
    fi
    for map_name in E1M1 E1M2 E4M1; do
        CHECKS=$((CHECKS + 1))
        if printf '%s\n' "${m3_release_iwad_output}" |
            grep -q -- "${map_name} independent raw COLORMAP mismatches: tables 0, texels 0"; then
            printf 'PASS: M3-07 %s raw COLORMAP is exhaustively identical\n' "${map_name}"
        else
            printf 'FAIL: M3-07 %s raw COLORMAP mismatch measurement missing\n%s\n' "${map_name}" "${m3_release_iwad_output}" >&2
            FAILURES=$((FAILURES + 1))
        fi
    done
    CHECKS=$((CHECKS + 1))
    if printf '%s\n' "${m3_release_iwad_output}" |
        grep -q -- 'E1M1 frame-pixel independent sample NOT RUN: no safe first-span one-sided middle (reason 3)'; then
        printf 'PASS: M3-07 E1M1 bounded frame-pixel oracle honestly NOT RUN with reason 3\n'
    else
        printf 'FAIL: M3-07 E1M1 bounded frame-pixel NOT RUN disclosure missing\n%s\n' "${m3_release_iwad_output}" >&2
        FAILURES=$((FAILURES + 1))
    fi
    CHECKS=$((CHECKS + 1))
    if printf '%s\n' "${m3_release_iwad_output}" |
        grep -q -- 'E1M2 independent first-span middle pixel samples matched 1, mismatches 0'; then
        printf 'PASS: M3-07 E1M2 bounded first-span pixel equals target\n'
    else
        printf 'FAIL: M3-07 E1M2 bounded first-span pixel measurement missing\n%s\n' "${m3_release_iwad_output}" >&2
        FAILURES=$((FAILURES + 1))
    fi
    CHECKS=$((CHECKS + 1))
    if printf '%s\n' "${m3_release_iwad_output}" |
        grep -q -- 'E4M1 independent first-span middle pixel samples matched 1, mismatches 0'; then
        printf 'PASS: M3-07 E4M1 bounded first-span pixel equals target\n'
    else
        printf 'FAIL: M3-07 E4M1 bounded first-span pixel measurement missing\n%s\n' "${m3_release_iwad_output}" >&2
        FAILURES=$((FAILURES + 1))
    fi
    CHECKS=$((CHECKS + 1))
    if printf '%s\n' "${m3_release_iwad_output}" |
        grep -q -- 'residual reference gap: whole clipped-span chronology'; then
        printf 'PASS: M3-07 RI04 reports the residual full-C-frame comparison gap\n'
    else
        printf 'FAIL: M3-07 RI04 residual reference gap disclosure missing\n%s\n' "${m3_release_iwad_output}" >&2
        FAILURES=$((FAILURES + 1))
    fi
    CHECKS=$((CHECKS + 1))
    if printf '%s\n' "${m3_release_iwad_output}" | grep -Eq -- 'owner IWAD remains unchanged'; then
        printf 'PASS: optional M3-07 owner IWAD read-only unchanged\n'
    else
        printf 'FAIL: optional M3-07 owner IWAD unchanged verification missing\n%s\n' "${m3_release_iwad_output}" >&2
        FAILURES=$((FAILURES + 1))
    fi
fi

printf '\n== M3-07 wall-only frame benchmark build ==\n'
run_build --check --m3-release-benchmark
CHECKS=$((CHECKS + 1))
if [ "${LAST_STATUS}" -eq 0 ]; then
    printf 'PASS: M3-07 frame benchmark syntax check exits with 0\n'
else
    printf 'FAIL: M3-07 frame benchmark syntax check exits with %s\n' "${LAST_STATUS}" >&2
    FAILURES=$((FAILURES + 1))
    printf 'Aborting: M3-07 frame benchmark syntax check failed.\n' >&2
    exit 1
fi

run_build --m3-release-benchmark
CHECKS=$((CHECKS + 1))
if [ "${LAST_STATUS}" -eq 0 ]; then
    printf 'PASS: M3-07 frame benchmark build exits with 0\n'
else
    printf 'FAIL: M3-07 frame benchmark build exits with %s\n' "${LAST_STATUS}" >&2
    FAILURES=$((FAILURES + 1))
    printf 'Aborting: M3-07 frame benchmark build failed.\n' >&2
    exit 1
fi

CHECKS=$((CHECKS + 1))
if [ -f "${M3_RELEASE_BENCHMARK_BIN}" ]; then
    printf 'PASS: M3-07 frame benchmark output exists: %s\n' "${M3_RELEASE_BENCHMARK_BIN}"
else
    printf 'FAIL: M3-07 frame benchmark output missing: %s\n' "${M3_RELEASE_BENCHMARK_BIN}" >&2
    FAILURES=$((FAILURES + 1))
    printf 'Aborting: M3-07 frame benchmark output missing.\n' >&2
    exit 1
fi

printf '\n== M3-07 wall-only frame benchmark (BEN01) ==\n'
m3_release_benchmark_output="$("${M3_RELEASE_BENCHMARK_BIN}" 2>&1)"
m3_release_benchmark_status=$?
CHECKS=$((CHECKS + 1))
if [ "${m3_release_benchmark_status}" -eq 0 ]; then
    printf 'PASS: M3-07 BEN01 frame benchmark exits with 0\n'
else
    printf 'FAIL: M3-07 BEN01 frame benchmark exits with %s\n' "${m3_release_benchmark_status}" >&2
    FAILURES=$((FAILURES + 1))
fi
CHECKS=$((CHECKS + 1))
if printf '%s\n' "${m3_release_benchmark_output}" | grep -Eq -- '^RESULT: PASS'; then
    printf 'PASS: M3-07 BEN01 reports PASS\n'
else
    printf 'FAIL: M3-07 BEN01 did not report PASS\n%s\n' "${m3_release_benchmark_output}" >&2
    FAILURES=$((FAILURES + 1))
fi
CHECKS=$((CHECKS + 1))
if printf '%s\n' "${m3_release_benchmark_output}" | grep -q -- 'Cases: 1, assertions: 67, failures: 0'; then
    printf 'PASS: M3-07 BEN01 runs 1 case/67 assertions/0 failures\n'
else
    printf 'FAIL: M3-07 BEN01 case/assertion totals differ\n%s\n' "${m3_release_benchmark_output}" >&2
    FAILURES=$((FAILURES + 1))
fi
CHECKS=$((CHECKS + 1))
if printf '%s\n' "${m3_release_benchmark_output}" | grep -q -- 'clock frequency 10000000 ticks/s, resolution 1 us'; then
    printf 'PASS: M3-07 BEN01 uses verified Windows QPC 10 MHz/1 us clock\n'
else
    printf 'FAIL: M3-07 BEN01 clock measurement missing\n%s\n' "${m3_release_benchmark_output}" >&2
    FAILURES=$((FAILURES + 1))
fi
for marker in 'cold end-to-end wall preview: cycles 2 warmup' 'warm textured frame-only: cycles 20 warmup' 'warm debug-colour frame-only: cycles 10 warmup'; do
    CHECKS=$((CHECKS + 1))
    if printf '%s\n' "${m3_release_benchmark_output}" | grep -q -- "${marker}"; then
        printf 'PASS: M3-07 BEN01 recorded %s\n' "${marker}"
    else
        printf 'FAIL: M3-07 BEN01 cycle-count marker missing: %s\n%s\n' "${marker}" "${m3_release_benchmark_output}" >&2
        FAILURES=$((FAILURES + 1))
    fi
done
CHECKS=$((CHECKS + 1))
if printf '%s\n' "${m3_release_benchmark_output}" |
    grep -q -- 'allocations: warm total 13 observed fixture budget 13; compose 3 unique'; then
    printf 'PASS: M3-07 BEN01 observed fixed pre-column allocation/composition counters\n'
else
    printf 'FAIL: M3-07 BEN01 allocation/composition printout missing\n%s\n' "${m3_release_benchmark_output}" >&2
    FAILURES=$((FAILURES + 1))
fi
CHECKS=$((CHECKS + 1))
if printf '%s\n' "${m3_release_benchmark_output}" |
    grep -q -- 'No WADReadLump/AllocateMemory/TextureCompose appears in the per-column'; then
    printf 'PASS: M3-07 BEN01 reports the static per-column draw-path audit\n'
else
    printf 'FAIL: M3-07 BEN01 static per-column audit line missing\n%s\n' "${m3_release_benchmark_output}" >&2
    FAILURES=$((FAILURES + 1))
fi

printf '\n== M4-01 visplane/real-flat unit test build ==\n'
run_build --check --plane-test
CHECKS=$((CHECKS + 1))
if [ "${LAST_STATUS}" -eq 0 ]; then
    printf 'PASS: M4-01 plane unit test syntax check exits with 0\n'
else
    printf 'FAIL: M4-01 plane unit test syntax check exits with %s\n' "${LAST_STATUS}" >&2
    FAILURES=$((FAILURES + 1))
    printf 'Aborting: M4-01 plane unit test syntax check failed.\n' >&2
    exit 1
fi
run_build --plane-test
CHECKS=$((CHECKS + 1))
if [ "${LAST_STATUS}" -eq 0 ]; then
    printf 'PASS: M4-01 plane unit test build exits with 0\n'
else
    printf 'FAIL: M4-01 plane unit test build exits with %s\n' "${LAST_STATUS}" >&2
    FAILURES=$((FAILURES + 1))
    printf 'Aborting: M4-01 plane unit test build failed.\n' >&2
    exit 1
fi
CHECKS=$((CHECKS + 1))
if [ -f "${PLANE_TEST_BIN}" ]; then
    printf 'PASS: M4-01 plane unit test output exists: %s\n' "${PLANE_TEST_BIN}"
else
    printf 'FAIL: M4-01 plane unit test output missing: %s\n' "${PLANE_TEST_BIN}" >&2
    FAILURES=$((FAILURES + 1))
    printf 'Aborting: M4-01 plane unit test output missing.\n' >&2
    exit 1
fi

printf '\n== M4-01 visplane/real-flat unit tests (PL01-PL60) ==\n'
plane_unit_output="$("${PLANE_TEST_BIN}" 2>&1)"
plane_unit_status=$?
CHECKS=$((CHECKS + 1))
if [ "${plane_unit_status}" -eq 0 ]; then
    printf 'PASS: synthetic M4-01 plane unit tests exit with 0\n'
else
    printf 'FAIL: synthetic M4-01 plane unit tests exit with %s\n' "${plane_unit_status}" >&2
    FAILURES=$((FAILURES + 1))
fi
CHECKS=$((CHECKS + 1))
if printf '%s\n' "${plane_unit_output}" | grep -Eq -- '^RESULT: PASS'; then
    printf 'PASS: M4-01 PL01-PL60 reports PASS\n'
else
    printf 'FAIL: M4-01 plane unit suite did not report PASS\n%s\n' "${plane_unit_output}" >&2
    FAILURES=$((FAILURES + 1))
fi
CHECKS=$((CHECKS + 1))
if printf '%s\n' "${plane_unit_output}" | grep -q -- 'Cases: 60, assertions: 214, failures: 0'; then
    printf 'PASS: M4-01 unit suite runs 60 cases/214 assertions/0 failures\n'
else
    printf 'FAIL: M4-01 plane unit case/assertion totals differ\n%s\n' "${plane_unit_output}" >&2
    FAILURES=$((FAILURES + 1))
fi
for marker in 'CASE PL01:' 'CASE PL60:'; do
    CHECKS=$((CHECKS + 1))
    if printf '%s\n' "${plane_unit_output}" | grep -q -- "${marker}"; then
        printf 'PASS: M4-01 unit suite actually executed %s\n' "${marker}"
    else
        printf 'FAIL: M4-01 plane unit execution marker %s missing\n%s\n' "${marker}" "${plane_unit_output}" >&2
        FAILURES=$((FAILURES + 1))
    fi
done

printf '\n== M4-01 synthetic combined wall+flat integration build ==\n'
run_build --check --plane-integration-test
CHECKS=$((CHECKS + 1))
if [ "${LAST_STATUS}" -eq 0 ]; then
    printf 'PASS: M4-01 synthetic plane integration syntax check exits with 0\n'
else
    printf 'FAIL: M4-01 synthetic plane integration syntax check exits with %s\n' "${LAST_STATUS}" >&2
    FAILURES=$((FAILURES + 1))
    printf 'Aborting: M4-01 synthetic plane integration syntax check failed.\n' >&2
    exit 1
fi
run_build --plane-integration-test
CHECKS=$((CHECKS + 1))
if [ "${LAST_STATUS}" -eq 0 ]; then
    printf 'PASS: M4-01 synthetic plane integration build exits with 0\n'
else
    printf 'FAIL: M4-01 synthetic plane integration build exits with %s\n' "${LAST_STATUS}" >&2
    FAILURES=$((FAILURES + 1))
    printf 'Aborting: M4-01 synthetic plane integration build failed.\n' >&2
    exit 1
fi
CHECKS=$((CHECKS + 1))
if [ -f "${PLANE_INTEGRATION_TEST_BIN}" ]; then
    printf 'PASS: M4-01 synthetic plane integration output exists: %s\n' "${PLANE_INTEGRATION_TEST_BIN}"
else
    printf 'FAIL: M4-01 synthetic plane integration output missing: %s\n' "${PLANE_INTEGRATION_TEST_BIN}" >&2
    FAILURES=$((FAILURES + 1))
    printf 'Aborting: M4-01 synthetic plane integration output missing.\n' >&2
    exit 1
fi

printf '\n== M4-01 synthetic combined wall+flat integration tests (PI01-PI03) ==\n'
plane_integration_output="$("${PLANE_INTEGRATION_TEST_BIN}" 2>&1)"
plane_integration_status=$?
CHECKS=$((CHECKS + 1))
if [ "${plane_integration_status}" -eq 0 ]; then
    printf 'PASS: synthetic M4-01 plane integration tests exit with 0\n'
else
    printf 'FAIL: synthetic M4-01 plane integration tests exit with %s\n' "${plane_integration_status}" >&2
    FAILURES=$((FAILURES + 1))
fi
CHECKS=$((CHECKS + 1))
if printf '%s\n' "${plane_integration_output}" | grep -Eq -- '^RESULT: PASS'; then
    printf 'PASS: M4-01 PI01-PI03 reports PASS\n'
else
    printf 'FAIL: M4-01 synthetic plane integration did not report PASS\n%s\n' "${plane_integration_output}" >&2
    FAILURES=$((FAILURES + 1))
fi
CHECKS=$((CHECKS + 1))
if printf '%s\n' "${plane_integration_output}" | grep -q -- 'Cases: 3, assertions: 76, failures: 0'; then
    printf 'PASS: M4-01 synthetic integration runs 3 cases/76 assertions/0 failures\n'
else
    printf 'FAIL: M4-01 synthetic integration case/assertion totals differ\n%s\n' "${plane_integration_output}" >&2
    FAILURES=$((FAILURES + 1))
fi
for marker in 'CASE PI01:' 'CASE PI02:' 'CASE PI03:'; do
    CHECKS=$((CHECKS + 1))
    if printf '%s\n' "${plane_integration_output}" | grep -q -- "${marker}"; then
        printf 'PASS: M4-01 synthetic integration actually executed %s\n' "${marker}"
    else
        printf 'FAIL: M4-01 synthetic integration execution marker %s missing\n%s\n' "${marker}" "${plane_integration_output}" >&2
        FAILURES=$((FAILURES + 1))
    fi
done

printf '\n== M4-01 optional IWAD combined walls+flats integration build ==\n'
run_build --check --plane-iwad-test
CHECKS=$((CHECKS + 1))
if [ "${LAST_STATUS}" -eq 0 ]; then
    printf 'PASS: M4-01 optional IWAD plane integration syntax check exits with 0\n'
else
    printf 'FAIL: M4-01 optional IWAD plane integration syntax check exits with %s\n' "${LAST_STATUS}" >&2
    FAILURES=$((FAILURES + 1))
    printf 'Aborting: M4-01 optional IWAD plane integration syntax check failed.\n' >&2
    exit 1
fi
run_build --plane-iwad-test
CHECKS=$((CHECKS + 1))
if [ "${LAST_STATUS}" -eq 0 ]; then
    printf 'PASS: M4-01 optional IWAD plane integration build exits with 0\n'
else
    printf 'FAIL: M4-01 optional IWAD plane integration build exits with %s\n' "${LAST_STATUS}" >&2
    FAILURES=$((FAILURES + 1))
    printf 'Aborting: M4-01 optional IWAD plane integration build failed.\n' >&2
    exit 1
fi
CHECKS=$((CHECKS + 1))
if [ -f "${PLANE_IWAD_TEST_BIN}" ]; then
    printf 'PASS: M4-01 optional IWAD plane integration output exists: %s\n' "${PLANE_IWAD_TEST_BIN}"
else
    printf 'FAIL: M4-01 optional IWAD plane integration output missing: %s\n' "${PLANE_IWAD_TEST_BIN}" >&2
    FAILURES=$((FAILURES + 1))
    printf 'Aborting: M4-01 optional IWAD plane integration output missing.\n' >&2
    exit 1
fi

printf '\n== M4-01 optional IWAD combined walls+flats tests (PI04) ==\n'
if [ -z "${IWAD_PATH}" ]; then
    plane_iwad_output="$("${PLANE_IWAD_TEST_BIN}" 2>&1)"
    plane_iwad_status=$?
    CHECKS=$((CHECKS + 1))
    if [ "${plane_iwad_status}" -eq 0 ]; then
        printf 'PASS: optional M4-01 PI04 tests exit with 0 without a WAD path\n'
    else
        printf 'FAIL: optional M4-01 PI04 tests exit with %s\n' "${plane_iwad_status}" >&2
        FAILURES=$((FAILURES + 1))
    fi
    CHECKS=$((CHECKS + 1))
    if printf '%s\n' "${plane_iwad_output}" | grep -q -- 'NOT RUN'; then
        printf 'PASS: optional M4-01 PI04 tests report NOT RUN without a path\n'
    else
        printf 'FAIL: optional M4-01 PI04 tests did not report NOT RUN\n%s\n' "${plane_iwad_output}" >&2
        FAILURES=$((FAILURES + 1))
    fi
    CHECKS=$((CHECKS + 1))
    if printf '%s\n' "${plane_iwad_output}" | grep -q -- 'Cases: 0, assertions: 0, failures: 0'; then
        printf 'PASS: optional M4-01 PI04 no-argument mode is clean\n'
    else
        printf 'FAIL: optional M4-01 PI04 no-argument totals differ\n%s\n' "${plane_iwad_output}" >&2
        FAILURES=$((FAILURES + 1))
    fi
else
    CHECKS=$((CHECKS + 1))
    if [ -f "${IWAD_PATH}" ]; then
        printf 'PASS: explicit owner IWAD path exists for M4-01\n'
    else
        printf 'FAIL: explicit owner IWAD path does not exist for M4-01\n' >&2
        FAILURES=$((FAILURES + 1))
    fi
    plane_iwad_output="$("${PLANE_IWAD_TEST_BIN}" "${IWAD_PATH}" 2>&1)"
    plane_iwad_status=$?
    CHECKS=$((CHECKS + 1))
    if [ "${plane_iwad_status}" -eq 0 ]; then
        printf 'PASS: optional M4-01 PI04 E1M1/E1M2/E4M1 integration exits with 0\n'
    else
        printf 'FAIL: optional M4-01 PI04 integration exits with %s\n' "${plane_iwad_status}" >&2
        FAILURES=$((FAILURES + 1))
    fi
    CHECKS=$((CHECKS + 1))
    if printf '%s\n' "${plane_iwad_output}" | grep -Eq -- '^RESULT: PASS'; then
        printf 'PASS: optional M4-01 PI04 reports PASS\n'
    else
        printf 'FAIL: optional M4-01 PI04 did not report PASS\n%s\n' "${plane_iwad_output}" >&2
        FAILURES=$((FAILURES + 1))
    fi
    CHECKS=$((CHECKS + 1))
    if printf '%s\n' "${plane_iwad_output}" | grep -q -- 'Cases: 1, assertions: 150, failures: 0'; then
        printf 'PASS: M4-01 PI04 runs 1 case/150 assertions/0 failures\n'
    else
        printf 'FAIL: M4-01 PI04 case/assertion totals differ\n%s\n' "${plane_iwad_output}" >&2
        FAILURES=$((FAILURES + 1))
    fi
    CHECKS=$((CHECKS + 1))
    if printf '%s\n' "${plane_iwad_output}" | grep -Eq -- 'matches known Ultimate Doom 1\.9ud identification 1'; then
        printf 'PASS: M4-01 PI04 observed the known owner IWAD identity\n'
    else
        printf 'FAIL: M4-01 PI04 known owner IWAD identity disclosure missing\n%s\n' "${plane_iwad_output}" >&2
        FAILURES=$((FAILURES + 1))
    fi
    for map_name in E1M1 E1M2 E4M1; do
        CHECKS=$((CHECKS + 1))
        if printf '%s\n' "${plane_iwad_output}" |
            grep -q -- "${map_name} new combined wall+flat frame #1 succeeds"; then
            printf 'PASS: optional M4-01 actually rendered %s combined frame\n' "${map_name}"
        else
            printf 'FAIL: optional M4-01 %s combined frame measurement missing\n%s\n' "${map_name}" "${plane_iwad_output}" >&2
            FAILURES=$((FAILURES + 1))
        fi
        CHECKS=$((CHECKS + 1))
        if printf '%s\n' "${plane_iwad_output}" |
            grep -q -- "${map_name} frozen M3-05 debug frame hash"; then
            printf 'PASS: optional M4-01 %s frozen M3-05 debug hash preserved\n' "${map_name}"
        else
            printf 'FAIL: optional M4-01 %s M3-05 debug preservation missing\n%s\n' "${map_name}" "${plane_iwad_output}" >&2
            FAILURES=$((FAILURES + 1))
        fi
    done
    for map_name in E1M1 E1M2; do
        CHECKS=$((CHECKS + 1))
        if printf '%s\n' "${plane_iwad_output}" |
            grep -q -- "${map_name} real FlatLoad 64x64 floor/ceiling pixels present"; then
            printf 'PASS: optional M4-01 %s real flats visibly present\n' "${map_name}"
        else
            printf 'FAIL: optional M4-01 %s real flat pixel evidence missing\n%s\n' "${map_name}" "${plane_iwad_output}" >&2
            FAILURES=$((FAILURES + 1))
        fi
    done
    CHECKS=$((CHECKS + 1))
    if printf '%s\n' "${plane_iwad_output}" | grep -q -- 'repeat combined full 64,000-byte frame identical'; then
        printf 'PASS: optional M4-01 combined frames repeat byte-for-byte\n'
    else
        printf 'FAIL: optional M4-01 combined repeat measurement missing\n%s\n' "${plane_iwad_output}" >&2
        FAILURES=$((FAILURES + 1))
    fi
    CHECKS=$((CHECKS + 1))
    if printf '%s\n' "${plane_iwad_output}" | grep -Eq -- 'owner IWAD MD5 fingerprint unchanged after read-only pass'; then
        printf 'PASS: optional M4-01 owner IWAD read-only MD5 unchanged\n'
    else
        printf 'FAIL: optional M4-01 owner IWAD unchanged verification missing\n%s\n' "${plane_iwad_output}" >&2
        FAILURES=$((FAILURES + 1))
    fi
fi

printf '\n== M4-02 sky unit test build ==\n'
run_build --check --sky-test
CHECKS=$((CHECKS + 1))
if [ "${LAST_STATUS}" -eq 0 ]; then
    printf 'PASS: M4-02 sky unit test syntax check exits with 0\n'
else
    printf 'FAIL: M4-02 sky unit test syntax check exits with %s\n' "${LAST_STATUS}" >&2
    FAILURES=$((FAILURES + 1))
    printf 'Aborting: M4-02 sky unit test syntax check failed.\n' >&2
    exit 1
fi
run_build --sky-test
CHECKS=$((CHECKS + 1))
if [ "${LAST_STATUS}" -eq 0 ]; then
    printf 'PASS: M4-02 sky unit test build exits with 0\n'
else
    printf 'FAIL: M4-02 sky unit test build exits with %s\n' "${LAST_STATUS}" >&2
    FAILURES=$((FAILURES + 1))
    printf 'Aborting: M4-02 sky unit test build failed.\n' >&2
    exit 1
fi
CHECKS=$((CHECKS + 1))
if [ -f "${SKY_TEST_BIN}" ]; then
    printf 'PASS: M4-02 sky unit test output exists: %s\n' "${SKY_TEST_BIN}"
else
    printf 'FAIL: M4-02 sky unit test output missing: %s\n' "${SKY_TEST_BIN}" >&2
    FAILURES=$((FAILURES + 1))
    printf 'Aborting: M4-02 sky unit test output missing.\n' >&2
    exit 1
fi

printf '\n== M4-02 sky mapping/frame/cache unit tests (SK01-SK48) ==\n'
sky_unit_output="$("${SKY_TEST_BIN}" 2>&1)"
sky_unit_status=$?
CHECKS=$((CHECKS + 1))
if [ "${sky_unit_status}" -eq 0 ]; then
    printf 'PASS: synthetic M4-02 sky unit tests exit with 0\n'
else
    printf 'FAIL: synthetic M4-02 sky unit tests exit with %s\n' "${sky_unit_status}" >&2
    FAILURES=$((FAILURES + 1))
fi
CHECKS=$((CHECKS + 1))
if printf '%s\n' "${sky_unit_output}" | grep -Eq -- '^RESULT: PASS'; then
    printf 'PASS: M4-02 SK01-SK48 reports PASS\n'
else
    printf 'FAIL: M4-02 sky unit suite did not report PASS\n%s\n' "${sky_unit_output}" >&2
    FAILURES=$((FAILURES + 1))
fi
CHECKS=$((CHECKS + 1))
if printf '%s\n' "${sky_unit_output}" | grep -q -- 'Cases: 48, assertions: 349, failures: 0'; then
    printf 'PASS: M4-02 unit suite runs 48 cases/349 assertions/0 failures\n'
else
    printf 'FAIL: M4-02 sky unit case/assertion totals differ\n%s\n' "${sky_unit_output}" >&2
    FAILURES=$((FAILURES + 1))
fi
for marker in 'CASE SK01:' 'CASE SK48:'; do
    CHECKS=$((CHECKS + 1))
    if printf '%s\n' "${sky_unit_output}" | grep -q -- "${marker}"; then
        printf 'PASS: M4-02 unit suite actually executed %s\n' "${marker}"
    else
        printf 'FAIL: M4-02 sky unit execution marker %s missing\n%s\n' "${marker}" "${sky_unit_output}" >&2
        FAILURES=$((FAILURES + 1))
    fi
done

printf '\n== M4-02 synthetic sky integration build ==\n'
run_build --check --sky-integration-test
CHECKS=$((CHECKS + 1))
if [ "${LAST_STATUS}" -eq 0 ]; then
    printf 'PASS: M4-02 synthetic sky integration syntax check exits with 0\n'
else
    printf 'FAIL: M4-02 synthetic sky integration syntax check exits with %s\n' "${LAST_STATUS}" >&2
    FAILURES=$((FAILURES + 1))
    printf 'Aborting: M4-02 synthetic sky integration syntax check failed.\n' >&2
    exit 1
fi
run_build --sky-integration-test
CHECKS=$((CHECKS + 1))
if [ "${LAST_STATUS}" -eq 0 ]; then
    printf 'PASS: M4-02 synthetic sky integration build exits with 0\n'
else
    printf 'FAIL: M4-02 synthetic sky integration build exits with %s\n' "${LAST_STATUS}" >&2
    FAILURES=$((FAILURES + 1))
    printf 'Aborting: M4-02 synthetic sky integration build failed.\n' >&2
    exit 1
fi
CHECKS=$((CHECKS + 1))
if [ -f "${SKY_INTEGRATION_TEST_BIN}" ]; then
    printf 'PASS: M4-02 synthetic sky integration output exists: %s\n' "${SKY_INTEGRATION_TEST_BIN}"
else
    printf 'FAIL: M4-02 synthetic sky integration output missing: %s\n' "${SKY_INTEGRATION_TEST_BIN}" >&2
    FAILURES=$((FAILURES + 1))
    printf 'Aborting: M4-02 synthetic sky integration output missing.\n' >&2
    exit 1
fi

printf '\n== M4-02 synthetic sky integration tests (SI01-SI03) ==\n'
sky_integration_output="$("${SKY_INTEGRATION_TEST_BIN}" 2>&1)"
sky_integration_status=$?
CHECKS=$((CHECKS + 1))
if [ "${sky_integration_status}" -eq 0 ]; then
    printf 'PASS: synthetic M4-02 sky integration tests exit with 0\n'
else
    printf 'FAIL: synthetic M4-02 sky integration tests exit with %s\n' "${sky_integration_status}" >&2
    FAILURES=$((FAILURES + 1))
fi
CHECKS=$((CHECKS + 1))
if printf '%s\n' "${sky_integration_output}" | grep -Eq -- '^RESULT: PASS'; then
    printf 'PASS: M4-02 SI01-SI03 reports PASS\n'
else
    printf 'FAIL: M4-02 synthetic sky integration did not report PASS\n%s\n' "${sky_integration_output}" >&2
    FAILURES=$((FAILURES + 1))
fi
CHECKS=$((CHECKS + 1))
if printf '%s\n' "${sky_integration_output}" | grep -q -- 'Cases: 3, assertions: 140, failures: 0'; then
    printf 'PASS: M4-02 synthetic integration runs 3 cases/140 assertions/0 failures\n'
else
    printf 'FAIL: M4-02 synthetic sky integration case/assertion totals differ\n%s\n' "${sky_integration_output}" >&2
    FAILURES=$((FAILURES + 1))
fi
for marker in 'CASE SI01:' 'CASE SI02:' 'CASE SI03:'; do
    CHECKS=$((CHECKS + 1))
    if printf '%s\n' "${sky_integration_output}" | grep -q -- "${marker}"; then
        printf 'PASS: M4-02 synthetic integration actually executed %s\n' "${marker}"
    else
        printf 'FAIL: M4-02 synthetic sky integration execution marker %s missing\n%s\n' "${marker}" "${sky_integration_output}" >&2
        FAILURES=$((FAILURES + 1))
    fi
done

printf '\n== M4-02 optional IWAD sky integration build ==\n'
run_build --check --sky-iwad-test
CHECKS=$((CHECKS + 1))
if [ "${LAST_STATUS}" -eq 0 ]; then
    printf 'PASS: M4-02 optional IWAD sky integration syntax check exits with 0\n'
else
    printf 'FAIL: M4-02 optional IWAD sky integration syntax check exits with %s\n' "${LAST_STATUS}" >&2
    FAILURES=$((FAILURES + 1))
    printf 'Aborting: M4-02 optional IWAD sky integration syntax check failed.\n' >&2
    exit 1
fi
run_build --sky-iwad-test
CHECKS=$((CHECKS + 1))
if [ "${LAST_STATUS}" -eq 0 ]; then
    printf 'PASS: M4-02 optional IWAD sky integration build exits with 0\n'
else
    printf 'FAIL: M4-02 optional IWAD sky integration build exits with %s\n' "${LAST_STATUS}" >&2
    FAILURES=$((FAILURES + 1))
    printf 'Aborting: M4-02 optional IWAD sky integration build failed.\n' >&2
    exit 1
fi
CHECKS=$((CHECKS + 1))
if [ -f "${SKY_IWAD_TEST_BIN}" ]; then
    printf 'PASS: M4-02 optional IWAD sky integration output exists: %s\n' "${SKY_IWAD_TEST_BIN}"
else
    printf 'FAIL: M4-02 optional IWAD sky integration output missing: %s\n' "${SKY_IWAD_TEST_BIN}" >&2
    FAILURES=$((FAILURES + 1))
    printf 'Aborting: M4-02 optional IWAD sky integration output missing.\n' >&2
    exit 1
fi

printf '\n== M4-02 optional IWAD sky integration tests (SI04) ==\n'
if [ -z "${IWAD_PATH}" ]; then
    sky_iwad_output="$("${SKY_IWAD_TEST_BIN}" 2>&1)"
    sky_iwad_status=$?
    CHECKS=$((CHECKS + 1))
    if [ "${sky_iwad_status}" -eq 0 ]; then
        printf 'PASS: optional M4-02 SI04 tests exit with 0 without a WAD path\n'
    else
        printf 'FAIL: optional M4-02 SI04 tests exit with %s\n' "${sky_iwad_status}" >&2
        FAILURES=$((FAILURES + 1))
    fi
    CHECKS=$((CHECKS + 1))
    if printf '%s\n' "${sky_iwad_output}" | grep -q -- 'NOT RUN'; then
        printf 'PASS: optional M4-02 SI04 tests report NOT RUN without a path\n'
    else
        printf 'FAIL: optional M4-02 SI04 tests did not report NOT RUN\n%s\n' "${sky_iwad_output}" >&2
        FAILURES=$((FAILURES + 1))
    fi
    CHECKS=$((CHECKS + 1))
    if printf '%s\n' "${sky_iwad_output}" | grep -q -- 'Cases: 0, assertions: 0, failures: 0'; then
        printf 'PASS: optional M4-02 SI04 no-argument mode is clean\n'
    else
        printf 'FAIL: optional M4-02 SI04 no-argument totals differ\n%s\n' "${sky_iwad_output}" >&2
        FAILURES=$((FAILURES + 1))
    fi
else
    CHECKS=$((CHECKS + 1))
    if [ -f "${IWAD_PATH}" ]; then
        printf 'PASS: explicit owner IWAD path exists for M4-02\n'
    else
        printf 'FAIL: explicit owner IWAD path does not exist for M4-02\n' >&2
        FAILURES=$((FAILURES + 1))
    fi
    sky_iwad_output="$("${SKY_IWAD_TEST_BIN}" "${IWAD_PATH}" 2>&1)"
    sky_iwad_status=$?
    CHECKS=$((CHECKS + 1))
    if [ "${sky_iwad_status}" -eq 0 ]; then
        printf 'PASS: optional M4-02 SI04 E1M1/E1M2/E4M1 integration exits with 0\n'
    else
        printf 'FAIL: optional M4-02 SI04 integration exits with %s\n' "${sky_iwad_status}" >&2
        FAILURES=$((FAILURES + 1))
    fi
    CHECKS=$((CHECKS + 1))
    if printf '%s\n' "${sky_iwad_output}" | grep -Eq -- '^RESULT: PASS'; then
        printf 'PASS: optional M4-02 SI04 reports PASS\n'
    else
        printf 'FAIL: optional M4-02 SI04 did not report PASS\n%s\n' "${sky_iwad_output}" >&2
        FAILURES=$((FAILURES + 1))
    fi
    CHECKS=$((CHECKS + 1))
    if printf '%s\n' "${sky_iwad_output}" | grep -q -- 'Cases: 1, assertions: 85, failures: 0'; then
        printf 'PASS: M4-02 SI04 runs 1 case/85 assertions/0 failures\n'
    else
        printf 'FAIL: M4-02 SI04 case/assertion totals differ\n%s\n' "${sky_iwad_output}" >&2
        FAILURES=$((FAILURES + 1))
    fi
    CHECKS=$((CHECKS + 1))
    if printf '%s\n' "${sky_iwad_output}" | grep -q -- 'known Ultimate Doom 1.9ud 1'; then
        printf 'PASS: M4-02 SI04 observed the known owner IWAD identity\n'
    else
        printf 'FAIL: M4-02 SI04 known IWAD identity observation missing\n%s\n' "${sky_iwad_output}" >&2
        FAILURES=$((FAILURES + 1))
    fi
    for map_name in E1M1 E1M2; do
        CHECKS=$((CHECKS + 1))
        if printf '%s\n' "${sky_iwad_output}" | grep -q -- "${map_name} no-sky frame byte-identical to legacy"; then
            printf 'PASS: optional M4-02 %s no-sky frame identical to legacy\n' "${map_name}"
        else
            printf 'FAIL: optional M4-02 %s no-sky identity measurement missing\n%s\n' "${map_name}" "${sky_iwad_output}" >&2
            FAILURES=$((FAILURES + 1))
        fi
    done
    CHECKS=$((CHECKS + 1))
    if printf '%s\n' "${sky_iwad_output}" | grep -q -- 'E4M1 layer coverage sums to 64,000'; then
        printf 'PASS: optional M4-02 E4M1 sky layer audit exact\n'
    else
        printf 'FAIL: optional M4-02 E4M1 sky layer audit missing\n%s\n' "${sky_iwad_output}" >&2
        FAILURES=$((FAILURES + 1))
    fi
    CHECKS=$((CHECKS + 1))
    if printf '%s\n' "${sky_iwad_output}" | grep -q -- 'E4M1 independent raw patch/COLORMAP sky texel samples match'; then
        printf 'PASS: optional M4-02 E4M1 raw sky texel samples match\n'
    else
        printf 'FAIL: optional M4-02 E4M1 raw sky texel measurement missing\n%s\n' "${sky_iwad_output}" >&2
        FAILURES=$((FAILURES + 1))
    fi
    CHECKS=$((CHECKS + 1))
    if printf '%s\n' "${sky_iwad_output}" | grep -q -- 'owner IWAD MD5 unchanged'; then
        printf 'PASS: optional M4-02 owner IWAD read-only MD5 unchanged\n'
    else
        printf 'FAIL: optional M4-02 owner IWAD unchanged verification missing\n%s\n' "${sky_iwad_output}" >&2
        FAILURES=$((FAILURES + 1))
    fi
fi

printf '\n== M4-03 masked midtexture/drawseg unit test build ==\n'
run_build --check --masked-test
CHECKS=$((CHECKS + 1))
if [ "${LAST_STATUS}" -eq 0 ]; then
    printf 'PASS: M4-03 masked unit test syntax check exits with 0\n'
else
    printf 'FAIL: M4-03 masked unit test syntax check exits with %s\n' "${LAST_STATUS}" >&2
    FAILURES=$((FAILURES + 1))
    printf 'Aborting: M4-03 masked unit test syntax check failed.\n' >&2
    exit 1
fi
run_build --masked-test
CHECKS=$((CHECKS + 1))
if [ "${LAST_STATUS}" -eq 0 ]; then
    printf 'PASS: M4-03 masked unit test build exits with 0\n'
else
    printf 'FAIL: M4-03 masked unit test build exits with %s\n' "${LAST_STATUS}" >&2
    FAILURES=$((FAILURES + 1))
    printf 'Aborting: M4-03 masked unit test build failed.\n' >&2
    exit 1
fi
CHECKS=$((CHECKS + 1))
if [ -f "${MASKED_TEST_BIN}" ]; then
    printf 'PASS: M4-03 masked unit test output exists: %s\n' "${MASKED_TEST_BIN}"
else
    printf 'FAIL: M4-03 masked unit test output missing: %s\n' "${MASKED_TEST_BIN}" >&2
    FAILURES=$((FAILURES + 1))
    printf 'Aborting: M4-03 masked unit test output missing.\n' >&2
    exit 1
fi

printf '\n== M4-03 masked midtexture/drawseg unit tests (DM01-DM64) ==\n'
masked_unit_output="$("${MASKED_TEST_BIN}" 2>&1)"
masked_unit_status=$?
CHECKS=$((CHECKS + 1))
if [ "${masked_unit_status}" -eq 0 ]; then
    printf 'PASS: synthetic M4-03 masked unit tests exit with 0\n'
else
    printf 'FAIL: synthetic M4-03 masked unit tests exit with %s\n' "${masked_unit_status}" >&2
    FAILURES=$((FAILURES + 1))
fi
CHECKS=$((CHECKS + 1))
if printf '%s\n' "${masked_unit_output}" | grep -Eq -- '^RESULT: PASS'; then
    printf 'PASS: M4-03 DM01-DM64 reports PASS\n'
else
    printf 'FAIL: M4-03 masked unit suite did not report PASS\n%s\n' "${masked_unit_output}" >&2
    FAILURES=$((FAILURES + 1))
fi
CHECKS=$((CHECKS + 1))
if printf '%s\n' "${masked_unit_output}" | grep -q -- 'Cases: 64, assertions: 199, failures: 0'; then
    printf 'PASS: M4-03 unit suite runs 64 cases/199 assertions/0 failures\n'
else
    printf 'FAIL: M4-03 masked unit case/assertion totals differ\n%s\n' "${masked_unit_output}" >&2
    FAILURES=$((FAILURES + 1))
fi
for marker in 'CASE DM01:' 'CASE DM64:'; do
    CHECKS=$((CHECKS + 1))
    if printf '%s\n' "${masked_unit_output}" | grep -q -- "${marker}"; then
        printf 'PASS: M4-03 unit execution marker %s present\n' "${marker}"
    else
        printf 'FAIL: M4-03 unit execution marker %s missing\n%s\n' "${marker}" "${masked_unit_output}" >&2
        FAILURES=$((FAILURES + 1))
    fi
done

printf '\n== M4-03 synthetic masked overlay integration build ==\n'
run_build --check --masked-integration-test
CHECKS=$((CHECKS + 1))
if [ "${LAST_STATUS}" -eq 0 ]; then
    printf 'PASS: M4-03 synthetic masked integration syntax check exits with 0\n'
else
    printf 'FAIL: M4-03 synthetic masked integration syntax check exits with %s\n' "${LAST_STATUS}" >&2
    FAILURES=$((FAILURES + 1))
    printf 'Aborting: M4-03 synthetic masked integration syntax check failed.\n' >&2
    exit 1
fi
run_build --masked-integration-test
CHECKS=$((CHECKS + 1))
if [ "${LAST_STATUS}" -eq 0 ]; then
    printf 'PASS: M4-03 synthetic masked integration build exits with 0\n'
else
    printf 'FAIL: M4-03 synthetic masked integration build exits with %s\n' "${LAST_STATUS}" >&2
    FAILURES=$((FAILURES + 1))
    printf 'Aborting: M4-03 synthetic masked integration build failed.\n' >&2
    exit 1
fi
CHECKS=$((CHECKS + 1))
if [ -f "${MASKED_INTEGRATION_TEST_BIN}" ]; then
    printf 'PASS: M4-03 synthetic masked integration output exists: %s\n' "${MASKED_INTEGRATION_TEST_BIN}"
else
    printf 'FAIL: M4-03 synthetic masked integration output missing: %s\n' "${MASKED_INTEGRATION_TEST_BIN}" >&2
    FAILURES=$((FAILURES + 1))
    printf 'Aborting: M4-03 synthetic masked integration output missing.\n' >&2
    exit 1
fi

printf '\n== M4-03 synthetic masked overlay integration tests (DI01-DI03) ==\n'
masked_integration_output="$("${MASKED_INTEGRATION_TEST_BIN}" 2>&1)"
masked_integration_status=$?
CHECKS=$((CHECKS + 1))
if [ "${masked_integration_status}" -eq 0 ]; then
    printf 'PASS: synthetic M4-03 masked integration tests exit with 0\n'
else
    printf 'FAIL: synthetic M4-03 masked integration tests exit with %s\n' "${masked_integration_status}" >&2
    FAILURES=$((FAILURES + 1))
fi
CHECKS=$((CHECKS + 1))
if printf '%s\n' "${masked_integration_output}" | grep -Eq -- '^RESULT: PASS'; then
    printf 'PASS: M4-03 DI01-DI03 reports PASS\n'
else
    printf 'FAIL: M4-03 synthetic masked integration did not report PASS\n%s\n' "${masked_integration_output}" >&2
    FAILURES=$((FAILURES + 1))
fi
CHECKS=$((CHECKS + 1))
if printf '%s\n' "${masked_integration_output}" | grep -q -- 'Cases: 3, assertions: 104, failures: 0'; then
    printf 'PASS: M4-03 synthetic integration runs 3 cases/104 assertions/0 failures\n'
else
    printf 'FAIL: M4-03 synthetic masked integration case/assertion totals differ\n%s\n' "${masked_integration_output}" >&2
    FAILURES=$((FAILURES + 1))
fi
for marker in 'CASE DI01:' 'CASE DI02:' 'CASE DI03:'; do
    CHECKS=$((CHECKS + 1))
    if printf '%s\n' "${masked_integration_output}" | grep -q -- "${marker}"; then
        printf 'PASS: M4-03 synthetic integration execution marker %s present\n' "${marker}"
    else
        printf 'FAIL: M4-03 synthetic integration marker %s missing\n%s\n' "${marker}" "${masked_integration_output}" >&2
        FAILURES=$((FAILURES + 1))
    fi
done

printf '\n== M4-03 optional IWAD masked overlay integration build ==\n'
run_build --check --masked-iwad-test
CHECKS=$((CHECKS + 1))
if [ "${LAST_STATUS}" -eq 0 ]; then
    printf 'PASS: M4-03 optional IWAD masked integration syntax check exits with 0\n'
else
    printf 'FAIL: M4-03 optional IWAD masked integration syntax check exits with %s\n' "${LAST_STATUS}" >&2
    FAILURES=$((FAILURES + 1))
    printf 'Aborting: M4-03 optional IWAD masked integration syntax check failed.\n' >&2
    exit 1
fi
run_build --masked-iwad-test
CHECKS=$((CHECKS + 1))
if [ "${LAST_STATUS}" -eq 0 ]; then
    printf 'PASS: M4-03 optional IWAD masked integration build exits with 0\n'
else
    printf 'FAIL: M4-03 optional IWAD masked integration build exits with %s\n' "${LAST_STATUS}" >&2
    FAILURES=$((FAILURES + 1))
    printf 'Aborting: M4-03 optional IWAD masked integration build failed.\n' >&2
    exit 1
fi
CHECKS=$((CHECKS + 1))
if [ -f "${MASKED_IWAD_TEST_BIN}" ]; then
    printf 'PASS: M4-03 optional IWAD masked integration output exists: %s\n' "${MASKED_IWAD_TEST_BIN}"
else
    printf 'FAIL: M4-03 optional IWAD masked integration output missing: %s\n' "${MASKED_IWAD_TEST_BIN}" >&2
    FAILURES=$((FAILURES + 1))
    printf 'Aborting: M4-03 optional IWAD masked integration output missing.\n' >&2
    exit 1
fi

printf '\n== M4-03 optional IWAD masked overlay integration tests (DI04) ==\n'
if [ -z "${IWAD_PATH}" ]; then
    masked_iwad_output="$("${MASKED_IWAD_TEST_BIN}" 2>&1)"
    masked_iwad_status=$?
    CHECKS=$((CHECKS + 1))
    if [ "${masked_iwad_status}" -eq 0 ]; then
        printf 'PASS: optional M4-03 DI04 tests exit with 0 without a WAD path\n'
    else
        printf 'FAIL: optional M4-03 DI04 tests exit with %s\n' "${masked_iwad_status}" >&2
        FAILURES=$((FAILURES + 1))
    fi
    CHECKS=$((CHECKS + 1))
    if printf '%s\n' "${masked_iwad_output}" | grep -q -- 'NOT RUN'; then
        printf 'PASS: optional M4-03 DI04 tests report NOT RUN without a path\n'
    else
        printf 'FAIL: optional M4-03 DI04 tests did not report NOT RUN\n%s\n' "${masked_iwad_output}" >&2
        FAILURES=$((FAILURES + 1))
    fi
    CHECKS=$((CHECKS + 1))
    if printf '%s\n' "${masked_iwad_output}" | grep -q -- 'Cases: 0, assertions: 0, failures: 0'; then
        printf 'PASS: optional M4-03 DI04 no-argument mode is clean\n'
    else
        printf 'FAIL: optional M4-03 DI04 no-argument totals differ\n%s\n' "${masked_iwad_output}" >&2
        FAILURES=$((FAILURES + 1))
    fi
else
    CHECKS=$((CHECKS + 1))
    if [ -f "${IWAD_PATH}" ]; then
        printf 'PASS: explicit owner IWAD path exists for M4-03\n'
    else
        printf 'FAIL: explicit owner IWAD path does not exist for M4-03\n' >&2
        FAILURES=$((FAILURES + 1))
    fi
    masked_iwad_output="$("${MASKED_IWAD_TEST_BIN}" "${IWAD_PATH}" 2>&1)"
    masked_iwad_status=$?
    CHECKS=$((CHECKS + 1))
    if [ "${masked_iwad_status}" -eq 0 ]; then
        printf 'PASS: optional M4-03 DI04 E1M1/E1M2/E4M1/E1M6 integration exits with 0\n'
    else
        printf 'FAIL: optional M4-03 DI04 integration exits with %s\n' "${masked_iwad_status}" >&2
        FAILURES=$((FAILURES + 1))
    fi
    CHECKS=$((CHECKS + 1))
    if printf '%s\n' "${masked_iwad_output}" | grep -Eq -- '^RESULT: PASS'; then
        printf 'PASS: optional M4-03 DI04 reports PASS\n'
    else
        printf 'FAIL: optional M4-03 DI04 did not report PASS\n%s\n' "${masked_iwad_output}" >&2
        FAILURES=$((FAILURES + 1))
    fi
    CHECKS=$((CHECKS + 1))
    if printf '%s\n' "${masked_iwad_output}" | grep -q -- 'Cases: 1, assertions: 119, failures: 0'; then
        printf 'PASS: M4-03 DI04 runs 1 case/119 assertions/0 failures\n'
    else
        printf 'FAIL: M4-03 DI04 case/assertion totals differ\n%s\n' "${masked_iwad_output}" >&2
        FAILURES=$((FAILURES + 1))
    fi
    CHECKS=$((CHECKS + 1))
    if printf '%s\n' "${masked_iwad_output}" | grep -q -- 'known Ultimate Doom 1.9ud 1'; then
        printf 'PASS: M4-03 DI04 observed the known owner IWAD identity\n'
    else
        printf 'FAIL: M4-03 DI04 known IWAD identity observation missing\n%s\n' "${masked_iwad_output}" >&2
        FAILURES=$((FAILURES + 1))
    fi
    for map_name in E1M1 E1M2 E4M1; do
        CHECKS=$((CHECKS + 1))
        if printf '%s\n' "${masked_iwad_output}" | grep -q -- "${map_name} masked overlay frame succeeds"; then
            printf 'PASS: optional M4-03 %s masked frame rendered\n' "${map_name}"
        else
            printf 'FAIL: optional M4-03 %s masked frame measurement missing\n%s\n' "${map_name}" "${masked_iwad_output}" >&2
            FAILURES=$((FAILURES + 1))
        fi
    done
    CHECKS=$((CHECKS + 1))
    if printf '%s\n' "${masked_iwad_output}" | grep -q -- 'E1M6 bounded player-start/heading view writes real masked pixels'; then
        printf 'PASS: optional M4-03 observed a real view with visible masked pixels\n'
    else
        printf 'FAIL: optional M4-03 real visible masked pixel observation missing\n%s\n' "${masked_iwad_output}" >&2
        FAILURES=$((FAILURES + 1))
    fi
    CHECKS=$((CHECKS + 1))
    if printf '%s\n' "${masked_iwad_output}" | grep -Eq -- 'E1M6 independent raw samples opaque/hole/clip [1-9][0-9]*/[1-9][0-9]*/[1-9][0-9]*; mismatches 0'; then
        printf 'PASS: optional M4-03 independently replayed raw PATCH/COLORMAP samples match\n'
    else
        printf 'FAIL: optional M4-03 independent raw sample verification missing\n%s\n' "${masked_iwad_output}" >&2
        FAILURES=$((FAILURES + 1))
    fi
    CHECKS=$((CHECKS + 1))
    if printf '%s\n' "${masked_iwad_output}" | grep -Eq -- 'E1M6 probe records/columns [0-9]+/[0-9]+; direct/composite columns [0-9]+/[0-9]+'; then
        printf 'PASS: optional M4-03 probe classifies every captured masked column\n'
    else
        printf 'FAIL: optional M4-03 probe classification summary missing\n%s\n' "${masked_iwad_output}" >&2
        FAILURES=$((FAILURES + 1))
    fi
    CHECKS=$((CHECKS + 1))
    if printf '%s\n' "${masked_iwad_output}" | grep -Eq -- 'out-of-post clamp [0-9]+; clipped/clamped/offscreen [0-9]+/[0-9]+/[0-9]+; cache direct/fallback columns [0-9]+/[0-9]+'; then
        printf 'PASS: optional M4-03 reports out-of-post clamp and composite fallback counters\n'
    else
        printf 'FAIL: optional M4-03 clamp/fallback counters missing\n%s\n' "${masked_iwad_output}" >&2
        FAILURES=$((FAILURES + 1))
    fi
    CHECKS=$((CHECKS + 1))
    if printf '%s\n' "${masked_iwad_output}" | grep -q -- 'no byte changed outside the overlay coverage mask'; then
        printf 'PASS: optional M4-03 overlay audit preserved bytes outside the overlay\n'
    else
        printf 'FAIL: optional M4-03 overlay audit measurement missing\n%s\n' "${masked_iwad_output}" >&2
        FAILURES=$((FAILURES + 1))
    fi
    CHECKS=$((CHECKS + 1))
    if printf '%s\n' "${masked_iwad_output}" | grep -q -- 'owner IWAD MD5 unchanged'; then
        printf 'PASS: optional M4-03 owner IWAD read-only MD5 unchanged\n'
    else
        printf 'FAIL: optional M4-03 owner IWAD unchanged verification missing\n%s\n' "${masked_iwad_output}" >&2
        FAILURES=$((FAILURES + 1))
    fi
fi

printf '\n== M4-03a renderer-correctness unit build ==\n'
run_build --check --renderer-correctness-test
CHECKS=$((CHECKS + 1))
if [ "${LAST_STATUS}" -eq 0 ]; then
    printf 'PASS: M4-03a renderer-correctness unit syntax check exits with 0\n'
else
    printf 'FAIL: M4-03a renderer-correctness unit syntax check exits with %s\n' "${LAST_STATUS}" >&2
    FAILURES=$((FAILURES + 1))
    exit 1
fi
run_build --renderer-correctness-test
CHECKS=$((CHECKS + 1))
if [ "${LAST_STATUS}" -eq 0 ]; then
    printf 'PASS: M4-03a renderer-correctness unit build exits with 0\n'
else
    printf 'FAIL: M4-03a renderer-correctness unit build exits with %s\n' "${LAST_STATUS}" >&2
    FAILURES=$((FAILURES + 1))
    exit 1
fi
if [ -f "${RENDERER_CORRECTNESS_TEST_BIN}" ]; then
    printf 'PASS: M4-03a renderer-correctness unit output exists\n'
else
    printf 'FAIL: M4-03a renderer-correctness unit output missing\n' >&2
    FAILURES=$((FAILURES + 1))
    exit 1
fi
renderer_correctness_unit_output="$("${RENDERER_CORRECTNESS_TEST_BIN}" 2>&1)"
renderer_correctness_unit_status=$?
CHECKS=$((CHECKS + 1))
if [ "${renderer_correctness_unit_status}" -eq 0 ]; then
    printf 'PASS: M4-03a RC01-RC18 unit tests exit with 0\n'
else
    printf 'FAIL: M4-03a RC01-RC18 unit tests exit with %s\n' "${renderer_correctness_unit_status}" >&2
    FAILURES=$((FAILURES + 1))
fi
if printf '%s\n' "${renderer_correctness_unit_output}" | grep -Eq -- '^RESULT: PASS'; then
    printf 'PASS: M4-03a RC01-RC18 reports PASS\n'
else
    printf 'FAIL: M4-03a RC01-RC18 did not report PASS\n%s\n' "${renderer_correctness_unit_output}" >&2
    FAILURES=$((FAILURES + 1))
fi
if printf '%s\n' "${renderer_correctness_unit_output}" | grep -q -- 'Cases: 18, assertions: 152, failures: 0'; then
    printf 'PASS: M4-03a unit suite runs 18 cases/152 assertions/0 failures\n'
else
    printf 'FAIL: M4-03a unit case/assertion totals differ\n%s\n' "${renderer_correctness_unit_output}" >&2
    FAILURES=$((FAILURES + 1))
fi

printf '\n== M4-03a renderer-correctness integration build ==\n'
run_build --check --renderer-correctness-integration-test
CHECKS=$((CHECKS + 1))
if [ "${LAST_STATUS}" -eq 0 ]; then
    printf 'PASS: M4-03a renderer-correctness integration syntax check exits with 0\n'
else
    printf 'FAIL: M4-03a renderer-correctness integration syntax check exits with %s\n' "${LAST_STATUS}" >&2
    FAILURES=$((FAILURES + 1))
    exit 1
fi
run_build --renderer-correctness-integration-test
CHECKS=$((CHECKS + 1))
if [ "${LAST_STATUS}" -eq 0 ]; then
    printf 'PASS: M4-03a renderer-correctness integration build exits with 0\n'
else
    printf 'FAIL: M4-03a renderer-correctness integration build exits with %s\n' "${LAST_STATUS}" >&2
    FAILURES=$((FAILURES + 1))
    exit 1
fi
if [ -f "${RENDERER_CORRECTNESS_INTEGRATION_TEST_BIN}" ]; then
    printf 'PASS: M4-03a renderer-correctness integration output exists\n'
else
    printf 'FAIL: M4-03a renderer-correctness integration output missing\n' >&2
    FAILURES=$((FAILURES + 1))
    exit 1
fi
renderer_correctness_integration_output="$("${RENDERER_CORRECTNESS_INTEGRATION_TEST_BIN}" 2>&1)"
renderer_correctness_integration_status=$?
CHECKS=$((CHECKS + 1))
if [ "${renderer_correctness_integration_status}" -eq 0 ]; then
    printf 'PASS: M4-03a RI01-RI03 synthetic integration exits with 0\n'
else
    printf 'FAIL: M4-03a RI01-RI03 synthetic integration exits with %s\n' "${renderer_correctness_integration_status}" >&2
    FAILURES=$((FAILURES + 1))
fi
if printf '%s\n' "${renderer_correctness_integration_output}" | grep -Eq -- '^RESULT: PASS'; then
    printf 'PASS: M4-03a RI01-RI03 reports PASS\n'
else
    printf 'FAIL: M4-03a RI01-RI03 did not report PASS\n%s\n' "${renderer_correctness_integration_output}" >&2
    FAILURES=$((FAILURES + 1))
fi
if printf '%s\n' "${renderer_correctness_integration_output}" | grep -q -- 'Cases: 3, assertions: 73, failures: 0'; then
    printf 'PASS: M4-03a integration runs 3 cases/73 assertions/0 failures\n'
else
    printf 'FAIL: M4-03a integration case/assertion totals differ\n%s\n' "${renderer_correctness_integration_output}" >&2
    FAILURES=$((FAILURES + 1))
fi

printf '\n== M4-03a owner replay/sweep build ==\n'
run_build --check --renderer-replay-iwad-test
CHECKS=$((CHECKS + 1))
if [ "${LAST_STATUS}" -eq 0 ]; then
    printf 'PASS: M4-03a owner replay syntax check exits with 0\n'
else
    printf 'FAIL: M4-03a owner replay syntax check exits with %s\n' "${LAST_STATUS}" >&2
    FAILURES=$((FAILURES + 1))
    exit 1
fi
run_build --renderer-replay-iwad-test
CHECKS=$((CHECKS + 1))
if [ "${LAST_STATUS}" -eq 0 ]; then
    printf 'PASS: M4-03a owner replay build exits with 0\n'
else
    printf 'FAIL: M4-03a owner replay build exits with %s\n' "${LAST_STATUS}" >&2
    FAILURES=$((FAILURES + 1))
    exit 1
fi
run_build --check --renderer-sweep-iwad-test
CHECKS=$((CHECKS + 1))
if [ "${LAST_STATUS}" -eq 0 ]; then
    printf 'PASS: M4-03a renderer sweep syntax check exits with 0\n'
else
    printf 'FAIL: M4-03a renderer sweep syntax check exits with %s\n' "${LAST_STATUS}" >&2
    FAILURES=$((FAILURES + 1))
    exit 1
fi
run_build --renderer-sweep-iwad-test
CHECKS=$((CHECKS + 1))
if [ "${LAST_STATUS}" -eq 0 ]; then
    printf 'PASS: M4-03a renderer sweep build exits with 0\n'
else
    printf 'FAIL: M4-03a renderer sweep build exits with %s\n' "${LAST_STATUS}" >&2
    FAILURES=$((FAILURES + 1))
    exit 1
fi

if [ -z "${IWAD_PATH}" ]; then
    replay_no_path="$("${RENDERER_REPLAY_IWAD_TEST_BIN}" 2>&1)"
    replay_no_path_status=$?
    CHECKS=$((CHECKS + 1))
    if [ "${replay_no_path_status}" -eq 0 ]; then
        printf 'PASS: M4-03a RR replay exits with 0 without a WAD path\n'
    else
        printf 'FAIL: M4-03a RR replay exits with %s without a WAD path\n' "${replay_no_path_status}" >&2
        FAILURES=$((FAILURES + 1))
    fi
    if printf '%s\n' "${replay_no_path}" | grep -q -- 'NOT RUN'; then
        printf 'PASS: M4-03a RR replay reports NOT RUN without a WAD path\n'
    else
        printf 'FAIL: M4-03a RR replay did not report NOT RUN\n' >&2
        FAILURES=$((FAILURES + 1))
    fi
    sweep_no_path="$("${RENDERER_SWEEP_IWAD_TEST_BIN}" 2>&1)"
    sweep_no_path_status=$?
    CHECKS=$((CHECKS + 1))
    if [ "${sweep_no_path_status}" -eq 0 ]; then
        printf 'PASS: M4-03a renderer sweep exits with 0 without a WAD path\n'
    else
        printf 'FAIL: M4-03a renderer sweep exits with %s without a WAD path\n' "${sweep_no_path_status}" >&2
        FAILURES=$((FAILURES + 1))
    fi
    if printf '%s\n' "${sweep_no_path}" | grep -q -- 'NOT RUN'; then
        printf 'PASS: M4-03a renderer sweep reports NOT RUN without a WAD path\n'
    else
        printf 'FAIL: M4-03a renderer sweep did not report NOT RUN\n' >&2
        FAILURES=$((FAILURES + 1))
    fi
else
    replay_output="$("${RENDERER_REPLAY_IWAD_TEST_BIN}" "${IWAD_PATH}" 2>&1)"
    replay_status=$?
    CHECKS=$((CHECKS + 1))
    if [ "${replay_status}" -eq 0 ]; then
        printf 'PASS: M4-03a RR01-RR05 owner replay exits with 0\n'
    else
        printf 'FAIL: M4-03a RR01-RR05 owner replay exits with %s\n' "${replay_status}" >&2
        FAILURES=$((FAILURES + 1))
    fi
    if printf '%s\n' "${replay_output}" | grep -Eq -- '^RESULT: PASS'; then
        printf 'PASS: M4-03a RR01-RR05 reports PASS\n'
    else
        printf 'FAIL: M4-03a RR01-RR05 did not report PASS\n%s\n' "${replay_output}" >&2
        FAILURES=$((FAILURES + 1))
    fi
    if printf '%s\n' "${replay_output}" | grep -q -- 'Cases: 6, assertions: 119, failures: 0'; then
        printf 'PASS: M4-03a RR replay runs 6 cases/119 assertions/0 failures\n'
    else
        printf 'FAIL: M4-03a RR replay totals differ\n%s\n' "${replay_output}" >&2
        FAILURES=$((FAILURES + 1))
    fi
    sweep_output="$("${RENDERER_SWEEP_IWAD_TEST_BIN}" "${IWAD_PATH}" 2>&1)"
    sweep_status=$?
    CHECKS=$((CHECKS + 1))
    if [ "${sweep_status}" -eq 0 ]; then
        printf 'PASS: M4-03a 288-scenario owner sweep exits with 0\n'
    else
        printf 'FAIL: M4-03a 288-scenario owner sweep exits with %s\n' "${sweep_status}" >&2
        FAILURES=$((FAILURES + 1))
    fi
    if printf '%s\n' "${sweep_output}" | grep -q -- 'scenarios=288 successes=288 failures=0'; then
        printf 'PASS: M4-03a sweep reports 288/288 successful scenarios\n'
    else
        printf 'FAIL: M4-03a sweep did not report 288/288 successes\n%s\n' "${sweep_output}" >&2
        FAILURES=$((FAILURES + 1))
    fi
fi
printf '\n== Smoke tests ==\n'

check_case '--version exits with 0 and prints DoomPB 0.4.0' 0 '^DoomPB 0\.4\.0$' --version
check_case '--help exits with 0 and prints usage' 0 '^Usage:' --help

# --help also has to mention both options; check that separately to keep the
# helper above readable.
CHECKS=$((CHECKS + 1))
help_output="$("${BIN}" --help 2>&1)"
if printf '%s\n' "${help_output}" | grep -q -- '--version' \
    && printf '%s\n' "${help_output}" | grep -q -- '--help'; then
    printf 'PASS: --help documents --help and --version\n'
else
    printf 'FAIL: --help does not document both options\n' >&2
    FAILURES=$((FAILURES + 1))
fi

CHECKS=$((CHECKS + 1))
if printf '%s\n' "${help_output}" | grep -q -- '--show-planes'; then
    printf 'PASS: --help documents the M4-01 --show-planes preview\n'
else
    printf 'FAIL: --help does not document --show-planes\n' >&2
    FAILURES=$((FAILURES + 1))
fi

CHECKS=$((CHECKS + 1))
if printf '%s\n' "${help_output}" | grep -q -- '--show-sky'; then
    printf 'PASS: --help documents the M4-02 --show-sky preview\n'
else
    printf 'FAIL: --help does not document --show-sky\n' >&2
    FAILURES=$((FAILURES + 1))
fi
CHECKS=$((CHECKS + 1))
if printf '%s\n' "${help_output}" | grep -q -- '--show-masked'; then
    printf 'PASS: --help documents the M4-03 --show-masked preview\n'
else
    printf 'FAIL: --help does not document --show-masked\n' >&2
    FAILURES=$((FAILURES + 1))
fi

check_case 'startup without arguments exits with 0' 0 'not implemented'
check_case 'unknown option exits with 2' 2 'unknown option' --definitely-not-an-option
check_case 'too many arguments exits with 2' 2 '' --version extra
check_case '--lump-info without a name exits with 2' 2 '' --lump-info
check_case 'missing WAD for --lump-info exits with 1' 1 '' --iwad definitely-missing-doompb.wad --lump-info PLAYPAL
check_case '--dump-info with --lump-info exits with 2' 2 '' --dump-info --lump-info PLAYPAL
check_case '--show-title without --iwad exits with 2' 2 '' --show-title
check_case 'missing WAD for --show-title exits with 1' 1 '' --iwad definitely-missing-doompb.wad --show-title
check_case '--dump-info with --show-title exits with 2' 2 '' --dump-info --show-title
check_case '--show-planes without --iwad exits with 2' 2 'requires' --show-planes
check_case '--show-planes without a map name exits with 2' 2 'requires a map name' --iwad definitely-missing-doompb.wad --show-planes
check_case 'missing WAD for --show-planes exits with 1' 1 'Cannot open WAD' --iwad definitely-missing-doompb.wad --show-planes E1M1
check_case '--show-planes with --show-walls exits with 2' 2 'may be used' --show-planes E1M1 --show-walls E1M1
check_case 'duplicate --show-planes exits with 2' 2 'duplicate' --show-planes E1M1 --show-planes E1M2
check_case 'extra --show-planes argument exits with 2' 2 'unknown option' --show-planes E1M1 extra
check_case '--show-sky without --iwad exits with 2' 2 'requires' --show-sky
check_case '--show-sky without a map name exits with 2' 2 'requires a map name' --iwad definitely-missing-doompb.wad --show-sky
check_case 'missing WAD for --show-sky exits with 1' 1 'Cannot open WAD' --iwad definitely-missing-doompb.wad --show-sky E1M1
check_case '--show-sky with --show-planes exits with 2' 2 'may be used' --show-sky E1M1 --show-planes E1M1
check_case 'duplicate --show-sky exits with 2' 2 'duplicate' --show-sky E1M1 --show-sky E1M2
check_case 'extra --show-sky argument exits with 2' 2 'unknown option' --show-sky E1M1 extra

if [ -n "${IWAD_PATH}" ] && [ -f "${IWAD_PATH}" ]; then
    printf '\n== Optional IWAD CLI map-info regression ==\n'
    for map_name in E1M1 E1M2 E4M1; do
        map_info_output="$("${BIN}" --iwad "${IWAD_PATH}" --map-info "${map_name}" 2>&1)"
        map_info_status=$?
        CHECKS=$((CHECKS + 1))
        if [ "${map_info_status}" -eq 0 ]; then
            printf 'PASS: --map-info %s exits with 0\n' "${map_name}"
        else
            printf 'FAIL: --map-info %s exits with %s\n' "${map_name}" "${map_info_status}" >&2
            FAILURES=$((FAILURES + 1))
        fi
        CHECKS=$((CHECKS + 1))
        if printf '%s\n' "${map_info_output}" | grep -Eq -- "^Map: ${map_name}$"; then
            printf 'PASS: --map-info %s prints canonical map identity\n' "${map_name}"
        else
            printf 'FAIL: --map-info %s map identity missing\n%s\n' "${map_name}" "${map_info_output}" >&2
            FAILURES=$((FAILURES + 1))
        fi
        CHECKS=$((CHECKS + 1))
        if printf '%s\n' "${map_info_output}" | grep -q -- '^BSP root:'; then
            printf 'PASS: --map-info %s reports its M2 BSP root\n' "${map_name}"
        else
            printf 'FAIL: --map-info %s BSP-root line missing\n' "${map_name}" >&2
            FAILURES=$((FAILURES + 1))
        fi
        CHECKS=$((CHECKS + 1))
        if printf '%s\n' "${map_info_output}" | grep -q -- '^Validation: OK'; then
            printf 'PASS: --map-info %s validates the level\n' "${map_name}"
        else
            printf 'FAIL: --map-info %s validation line missing\n' "${map_name}" >&2
            FAILURES=$((FAILURES + 1))
        fi
    done
fi

printf '\n== M4-04 sprite suites ==\n'
sprite_unit_bin="${REPO_ROOT}/build/DoomPB-M4SpriteUnitTests"
sprite_integration_bin="${REPO_ROOT}/build/DoomPB-M4SpriteTests"
sprite_iwad_bin="${REPO_ROOT}/build/DoomPB-M4SpriteIwadTests"
sprite_sweep_bin="${REPO_ROOT}/build/DoomPB-M4SpriteSweepIwadTests"

"${BUILD_SCRIPT}" --sprite-render-test
CHECKS=$((CHECKS + 1))
sprite_unit_output="$("${sprite_unit_bin}" 2>&1)"
sprite_unit_status=$?
if [ "${sprite_unit_status}" -eq 0 ] && printf '%s\n' "${sprite_unit_output}" | grep -Eq 'cases=64 assertions=[0-9]+ failures=0'; then
    printf 'PASS: M4-04 SP01-SP64 unit suite runs 64 cases/0 failures\n'
else
    printf 'FAIL: M4-04 sprite unit suite failed\n%s\n' "${sprite_unit_output}" >&2
    FAILURES=$((FAILURES + 1))
fi

"${BUILD_SCRIPT}" --sprite-integration-test
CHECKS=$((CHECKS + 1))
sprite_integration_output="$("${sprite_integration_bin}" 2>&1)"
sprite_integration_status=$?
if [ "${sprite_integration_status}" -eq 0 ] && printf '%s\n' "${sprite_integration_output}" | grep -Eq 'cases=4 assertions=[0-9]+ failures=0'; then
    printf 'PASS: M4-04 SPI01-SPI04 synthetic integration runs 4 cases/0 failures\n'
else
    printf 'FAIL: M4-04 synthetic sprite integration failed\n%s\n' "${sprite_integration_output}" >&2
    FAILURES=$((FAILURES + 1))
fi

"${BUILD_SCRIPT}" --sprite-iwad-test
"${BUILD_SCRIPT}" --sprite-sweep-iwad-test
CHECKS=$((CHECKS + 1))
if [ -z "${IWAD_PATH}" ] || [ ! -f "${IWAD_PATH}" ]; then
    sprite_iwad_no_path="$("${sprite_iwad_bin}" 2>&1)"
    sprite_iwad_no_path_status=$?
    sprite_sweep_no_path="$("${sprite_sweep_bin}" 2>&1)"
    sprite_sweep_no_path_status=$?
    if [ "${sprite_iwad_no_path_status}" -eq 0 ] && [ "${sprite_sweep_no_path_status}" -eq 0 ] &&
       printf '%s\n' "${sprite_iwad_no_path}" | grep -q 'NOT RUN' &&
       printf '%s\n' "${sprite_sweep_no_path}" | grep -q 'NOT RUN'; then
        printf 'PASS: M4-04 owner harnesses report NOT RUN without an IWAD\n'
    else
        printf 'FAIL: M4-04 optional harness NOT RUN contract failed\n' >&2
        FAILURES=$((FAILURES + 1))
    fi
else
    sprite_iwad_output="$("${sprite_iwad_bin}" "${IWAD_PATH}" 2>&1)"
    sprite_iwad_status=$?
    sprite_sweep_output="$("${sprite_sweep_bin}" "${IWAD_PATH}" 2>&1)"
    sprite_sweep_status=$?
    CHECKS=$((CHECKS + 1))
    if [ "${sprite_iwad_status}" -eq 0 ] && printf '%s\n' "${sprite_iwad_output}" | grep -Eq 'cases=5 assertions=[0-9]+ failures=0'; then
        printf 'PASS: M4-04 owner replay runs 5 cases/0 failures\n'
    else
        printf 'FAIL: M4-04 owner replay failed\n%s\n' "${sprite_iwad_output}" >&2
        FAILURES=$((FAILURES + 1))
    fi
    CHECKS=$((CHECKS + 1))
    if [ "${sprite_sweep_status}" -eq 0 ] &&
       printf '%s\n' "${sprite_sweep_output}" | grep -q 'scenarios=288 successes=288 failures=0'; then
        printf 'PASS: M4-04 sprite-enabled sweep reports 288/288 scenarios\n'
    else
        printf 'FAIL: M4-04 sprite sweep failed\n%s\n' "${sprite_sweep_output}" >&2
        FAILURES=$((FAILURES + 1))
    fi
fi

printf '\n== M4-05 PSprite suites ==\n'
psprite_unit_bin="${REPO_ROOT}/build/DoomPB-M4PSpriteUnitTests"
psprite_integration_bin="${REPO_ROOT}/build/DoomPB-M4PSpriteTests"
psprite_iwad_bin="${REPO_ROOT}/build/DoomPB-M4PSpriteIwadTests"
psprite_sweep_bin="${REPO_ROOT}/build/DoomPB-M4PSpriteSweepIwadTests"

"${BUILD_SCRIPT}" --psprite-test
CHECKS=$((CHECKS + 1))
psprite_unit_output="$("${psprite_unit_bin}" 2>&1)"
psprite_unit_status=$?
if [ "${psprite_unit_status}" -eq 0 ] && printf '%s\n' "${psprite_unit_output}" | grep -Eq 'cases=56 assertions=[0-9]+ failures=0'; then
    printf 'PASS: M4-05 PW01-PW56 unit suite runs 56 cases/0 failures\n'
else
    printf 'FAIL: M4-05 PSprite unit suite failed\n%s\n' "${psprite_unit_output}" >&2
    FAILURES=$((FAILURES + 1))
fi

"${BUILD_SCRIPT}" --psprite-integration-test
CHECKS=$((CHECKS + 1))
psprite_integration_output="$("${psprite_integration_bin}" 2>&1)"
psprite_integration_status=$?
if [ "${psprite_integration_status}" -eq 0 ] && printf '%s\n' "${psprite_integration_output}" | grep -Eq 'cases=4 assertions=[0-9]+ failures=0'; then
    printf 'PASS: M4-05 PIW01-PIW04 synthetic integration runs 4 cases/0 failures\n'
else
    printf 'FAIL: M4-05 PSprite synthetic integration failed\n%s\n' "${psprite_integration_output}" >&2
    FAILURES=$((FAILURES + 1))
fi

"${BUILD_SCRIPT}" --psprite-iwad-test
"${BUILD_SCRIPT}" --psprite-sweep-iwad-test
CHECKS=$((CHECKS + 1))
if [ -z "${IWAD_PATH}" ] || [ ! -f "${IWAD_PATH}" ]; then
    psprite_iwad_no_path="$("${psprite_iwad_bin}" 2>&1)"
    psprite_iwad_no_path_status=$?
    psprite_sweep_no_path="$("${psprite_sweep_bin}" 2>&1)"
    psprite_sweep_no_path_status=$?
    if [ "${psprite_iwad_no_path_status}" -eq 0 ] && [ "${psprite_sweep_no_path_status}" -eq 0 ] &&
       printf '%s\n' "${psprite_iwad_no_path}" | grep -q 'NOT RUN' &&
       printf '%s\n' "${psprite_sweep_no_path}" | grep -q 'NOT RUN'; then
        printf 'PASS: M4-05 owner harnesses report NOT RUN without an IWAD\n'
    else
        printf 'FAIL: M4-05 optional harness NOT RUN contract failed\n' >&2
        FAILURES=$((FAILURES + 1))
    fi
else
    psprite_iwad_output="$("${psprite_iwad_bin}" "${IWAD_PATH}" 2>&1)"
    psprite_iwad_status=$?
    psprite_sweep_output="$("${psprite_sweep_bin}" "${IWAD_PATH}" 2>&1)"
    psprite_sweep_status=$?
    CHECKS=$((CHECKS + 1))
    if [ "${psprite_iwad_status}" -eq 0 ] && printf '%s\n' "${psprite_iwad_output}" | grep -Eq 'cases=6 assertions=[0-9]+ failures=0'; then
        printf 'PASS: M4-05 PWR01-PWR06 owner replay runs 6 cases/0 failures\n'
    else
        printf 'FAIL: M4-05 owner replay failed\n%s\n' "${psprite_iwad_output}" >&2
        FAILURES=$((FAILURES + 1))
    fi
    CHECKS=$((CHECKS + 1))
    if [ "${psprite_sweep_status}" -eq 0 ] &&
       printf '%s\n' "${psprite_sweep_output}" | grep -q 'scenarios=288 failures=0'; then
        printf 'PASS: M4-05 PSprite-enabled sweep reports 288/288 scenarios\n'
    else
        printf 'FAIL: M4-05 PSprite sweep failed\n%s\n' "${psprite_sweep_output}" >&2
        FAILURES=$((FAILURES + 1))
    fi
fi

CHECKS=$((CHECKS + 1))
if printf '%s\n' "${help_output}" | grep -q -- '--show-sprites'; then
    printf 'PASS: --help documents the M4-04 --show-sprites preview\n'
else
    printf 'FAIL: --help does not document --show-sprites\n' >&2
    FAILURES=$((FAILURES + 1))
fi
check_case '--show-sprites without --iwad exits with 2' 2 'requires' --show-sprites
check_case 'missing WAD for --show-sprites exits with 1' 1 'Cannot open WAD' --iwad definitely-missing-doompb.wad --show-sprites E1M1
check_case '--show-masked/--show-sprites conflict exits with 2' 2 'may be used' --show-masked E1M1 --show-sprites E1M1
check_case 'duplicate --show-sprites exits with 2' 2 'duplicate' --show-sprites E1M1 --show-sprites E1M2

CHECKS=$((CHECKS + 1))
if printf '%s\n' "${help_output}" | grep -q -- '--show-weapon'; then
    printf 'PASS: --help documents the M4-05 --show-weapon preview\n'
else
    printf 'FAIL: --help does not document --show-weapon\n' >&2
    FAILURES=$((FAILURES + 1))
fi
check_case '--show-weapon without --iwad exits with 2' 2 'requires' --show-weapon
check_case '--weapon without --show-weapon exits with 2' 2 'require' --weapon pistol
check_case '--weapon-flash on fist exits with 2' 2 'S_NULL' --iwad definitely-missing-doompb.wad --show-weapon E1M1 --weapon fist --weapon-flash
check_case 'supershotgun is rejected with 2' 2 'Doom II' --iwad definitely-missing-doompb.wad --show-weapon E1M1 --weapon supershotgun

printf '\n== M4-06 animation suites ==\n'
animation_unit_bin="${REPO_ROOT}/build/DoomPB-M4AnimationUnitTests"
animation_integration_bin="${REPO_ROOT}/build/DoomPB-M4AnimationTests"
animation_iwad_bin="${REPO_ROOT}/build/DoomPB-M4AnimationIwadTests"
animation_sweep_bin="${REPO_ROOT}/build/DoomPB-M4AnimationSweepIwadTests"

"${BUILD_SCRIPT}" --animation-test
animation_unit_output="$("${animation_unit_bin}" 2>&1)"
animation_unit_status=$?
if [ "${animation_unit_status}" -eq 0 ] && printf '%s\n' "${animation_unit_output}" | grep -Eq 'cases=56 assertions=[0-9]+ failures=0'; then
    printf 'PASS: M4-06 AN01-AN56 unit suite\n'
    CHECKS=$((CHECKS + 1))
else
    printf 'FAIL: M4-06 animation unit suite failed\n%s\n' "${animation_unit_output}" >&2
    FAILURES=$((FAILURES + 1))
fi

"${BUILD_SCRIPT}" --animation-integration-test
animation_integration_output="$("${animation_integration_bin}" 2>&1)"
animation_integration_status=$?
if [ "${animation_integration_status}" -eq 0 ] && printf '%s\n' "${animation_integration_output}" | grep -Eq 'cases=4 assertions=[0-9]+ failures=0'; then
    printf 'PASS: M4-06 ANI01-ANI04 synthetic integration\n'
    CHECKS=$((CHECKS + 1))
else
    printf 'FAIL: M4-06 animation synthetic integration failed\n%s\n' "${animation_integration_output}" >&2
    FAILURES=$((FAILURES + 1))
fi

"${BUILD_SCRIPT}" --animation-iwad-test
"${BUILD_SCRIPT}" --animation-sweep-iwad-test
if [ -z "${IWAD_PATH}" ]; then
    animation_iwad_no_path="$("${animation_iwad_bin}" 2>&1)"
    animation_iwad_no_path_status=$?
    animation_sweep_no_path="$("${animation_sweep_bin}" 2>&1)"
    animation_sweep_no_path_status=$?
    if [ "${animation_iwad_no_path_status}" -eq 0 ] && [ "${animation_sweep_no_path_status}" -eq 0 ] &&
        printf '%s\n' "${animation_iwad_no_path}" | grep -q 'NOT RUN' &&
        printf '%s\n' "${animation_sweep_no_path}" | grep -q 'NOT RUN'; then
        printf 'PASS: M4-06 optional owner animation harnesses report NOT RUN\n'
        CHECKS=$((CHECKS + 1))
    else
        printf 'FAIL: M4-06 optional owner animation harnesses did not report NOT RUN\n' >&2
        FAILURES=$((FAILURES + 1))
    fi
else
    animation_iwad_output="$("${animation_iwad_bin}" "${IWAD_PATH}" 2>&1)"
    animation_iwad_status=$?
    animation_sweep_output="$("${animation_sweep_bin}" "${IWAD_PATH}" 2>&1)"
    animation_sweep_status=$?
    if [ "${animation_iwad_status}" -eq 0 ] && printf '%s\n' "${animation_iwad_output}" | grep -Eq 'cases=6 assertions=[0-9]+ failures=0'; then
        printf 'PASS: M4-06 ANR01-ANR06 owner replay\n'
        CHECKS=$((CHECKS + 1))
    else
        printf 'FAIL: M4-06 owner animation replay failed\n%s\n' "${animation_iwad_output}" >&2
        FAILURES=$((FAILURES + 1))
    fi
    if [ "${animation_sweep_status}" -eq 0 ] && printf '%s\n' "${animation_sweep_output}" | grep -q 'scenarios=576 failures=0' &&
        printf '%s\n' "${animation_sweep_output}" | grep -q 'repeat_renders=576'; then
        printf 'PASS: M4-06 animation-enabled owner sweep 576/576\n'
        CHECKS=$((CHECKS + 1))
    else
        printf 'FAIL: M4-06 animation-enabled owner sweep failed\n%s\n' "${animation_sweep_output}" >&2
        FAILURES=$((FAILURES + 1))
    fi
fi

CHECKS=$((CHECKS + 1))
if printf '%s\n' "${help_output}" | grep -q -- '--leveltime'; then
    printf 'PASS: --help documents the M4-06 --leveltime option\n'
else
    printf 'FAIL: --help does not document --leveltime\n' >&2
    FAILURES=$((FAILURES + 1))
fi
check_case '--leveltime 0 accepted reaches WAD open' 1 'Cannot open WAD' --iwad definitely-missing-doompb.wad --show-planes E1M1 --leveltime 0
check_case '--leveltime 2147483647 accepted reaches WAD open' 1 'Cannot open WAD' --iwad definitely-missing-doompb.wad --show-planes E1M1 --leveltime 2147483647
check_case 'negative --leveltime exits with 2' 2 'strict decimal' --iwad definitely-missing-doompb.wad --show-planes E1M1 --leveltime -1
check_case 'overflowing --leveltime exits with 2' 2 'strict decimal' --iwad definitely-missing-doompb.wad --show-planes E1M1 --leveltime 2147483648
check_case 'fractional --leveltime exits with 2' 2 'strict decimal' --iwad definitely-missing-doompb.wad --show-planes E1M1 --leveltime 1.5
check_case 'missing --leveltime value exits with 2' 2 'requires a tic value' --iwad definitely-missing-doompb.wad --show-planes E1M1 --leveltime
check_case 'duplicate --leveltime exits with 2' 2 'duplicate' --iwad definitely-missing-doompb.wad --show-planes E1M1 --leveltime 8 --leveltime 8
check_case '--leveltime with --show-walls exits with 2' 2 'valid only with' --iwad definitely-missing-doompb.wad --show-walls E1M1 --leveltime 8
check_case '--leveltime without a mode exits with 2' 2 'valid only with' --leveltime 8

printf '\n== M5-01 tic scheduler/loop suites ==\n'
tic_test_bin="${REPO_ROOT}/build/DoomPB-TicSchedulerTests"
tic_integration_bin="${REPO_ROOT}/build/DoomPB-M5TicIntegrationTests"
tic_iwad_bin="${REPO_ROOT}/build/DoomPB-M5TicIwadTests"

"${BUILD_SCRIPT}" --check --tic-test
tic_unit_check_status=$?
CHECKS=$((CHECKS + 1))
if [ "${tic_unit_check_status}" -eq 0 ]; then
    printf 'PASS: M5-01 tic unit syntax check passes\n'
else
    printf 'FAIL: M5-01 tic unit syntax check failed\n' >&2
    FAILURES=$((FAILURES + 1))
fi
"${BUILD_SCRIPT}" --tic-test
tic_unit_output="$("${tic_test_bin}" 2>&1)"
tic_unit_status=$?
CHECKS=$((CHECKS + 1))
if [ "${tic_unit_status}" -eq 0 ] && printf '%s\n' "${tic_unit_output}" | grep -Eq 'cases=48 assertions=[0-9]+ failures=0'; then
    printf 'PASS: M5-01 TIC01-TIC48 unit suite runs 48 cases/0 failures\n'
else
    printf 'FAIL: M5-01 tic unit suite failed\n%s\n' "${tic_unit_output}" >&2
    FAILURES=$((FAILURES + 1))
fi

"${BUILD_SCRIPT}" --check --tic-integration-test
tic_integration_check_status=$?
CHECKS=$((CHECKS + 1))
if [ "${tic_integration_check_status}" -eq 0 ]; then
    printf 'PASS: M5-01 tic integration syntax check passes\n'
else
    printf 'FAIL: M5-01 tic integration syntax check failed\n' >&2
    FAILURES=$((FAILURES + 1))
fi
"${BUILD_SCRIPT}" --tic-integration-test
tic_integration_output="$("${tic_integration_bin}" 2>&1)"
tic_integration_status=$?
CHECKS=$((CHECKS + 1))
if [ "${tic_integration_status}" -eq 0 ] && printf '%s\n' "${tic_integration_output}" | grep -Eq 'cases=4 assertions=[0-9]+ failures=0'; then
    printf 'PASS: M5-01 TLI01-TLI04 integration suite runs 4 cases/0 failures\n'
else
    printf 'FAIL: M5-01 tic integration suite failed\n%s\n' "${tic_integration_output}" >&2
    FAILURES=$((FAILURES + 1))
fi

"${BUILD_SCRIPT}" --check --tic-iwad-test
tic_iwad_check_status=$?
CHECKS=$((CHECKS + 1))
if [ "${tic_iwad_check_status}" -eq 0 ]; then
    printf 'PASS: M5-01 owner tic replay syntax check passes\n'
else
    printf 'FAIL: M5-01 owner tic replay syntax check failed\n' >&2
    FAILURES=$((FAILURES + 1))
fi
"${BUILD_SCRIPT}" --tic-iwad-test
if [ -z "${IWAD_PATH}" ] || [ ! -f "${IWAD_PATH}" ]; then
    tic_iwad_no_path="$("${tic_iwad_bin}" 2>&1)"
    tic_iwad_no_path_status=$?
    CHECKS=$((CHECKS + 1))
    if [ "${tic_iwad_no_path_status}" -eq 0 ] && printf '%s\n' "${tic_iwad_no_path}" | grep -q 'NOT RUN' &&
       printf '%s\n' "${tic_iwad_no_path}" | grep -q 'cases=0 assertions=0 failures=0'; then
        printf 'PASS: M5-01 optional owner tic replay reports NOT RUN without a path\n'
    else
        printf 'FAIL: M5-01 optional owner tic replay NOT RUN contract failed\n' >&2
        FAILURES=$((FAILURES + 1))
    fi
else
    tic_iwad_output="$("${tic_iwad_bin}" "${IWAD_PATH}" 2>&1)"
    tic_iwad_status=$?
    CHECKS=$((CHECKS + 1))
    if [ "${tic_iwad_status}" -eq 0 ] && printf '%s\n' "${tic_iwad_output}" | grep -Eq 'cases=2 assertions=[0-9]+ failures=0' &&
       printf '%s\n' "${tic_iwad_output}" | grep -q 'ACTIVE cycles=13 texture=9 flat=4 skipped=9 global_lcm=96' &&
       printf '%s\n' "${tic_iwad_output}" | grep -q 'IWAD size=12408292 md5=c4fe9fd920207691a9f493668e0a2083'; then
        printf 'PASS: M5-01 TLR01-TLR02 owner replay runs 2 cases/0 failures\n'
    else
        printf 'FAIL: M5-01 owner tic replay failed\n%s\n' "${tic_iwad_output}" >&2
        FAILURES=$((FAILURES + 1))
    fi
fi

CHECKS=$((CHECKS + 1))
if printf '%s\n' "${help_output}" | grep -q -- '--run-tics' &&
   printf '%s\n' "${help_output}" | grep -q -- '--tic-window'; then
    printf 'PASS: --help documents M5-01 --run-tics/--tic-window\n'
else
    printf 'FAIL: --help does not document M5-01 options\n' >&2
    FAILURES=$((FAILURES + 1))
fi
check_case '--run-tics missing value exits with 2' 2 'requires a count' --run-tics
check_case '--run-tics zero exits with 2' 2 'strict unsigned decimal' --run-tics 0
check_case '--run-tics above max exits with 2' 2 'strict unsigned decimal' --run-tics 3501
check_case '--tic-window without --run-tics exits with 2' 2 'valid only' --tic-window
check_case '--run-tics with --leveltime exits with 2' 2 'standalone clock-only' --run-tics 1 --leveltime 0
check_case '--run-tics with --iwad exits with 2' 2 'standalone clock-only' --run-tics 1 --iwad definitely-missing-doompb.wad
m5_tic_out="$("${BIN}" --run-tics 1 2>&1)"
m5_tic_status=$?
CHECKS=$((CHECKS + 1))
if [ "${m5_tic_status}" -eq 0 ] && printf '%s\n' "${m5_tic_out}" | grep -q 'stop_reason=TICK_LIMIT' &&
   printf '%s\n' "${m5_tic_out}" | grep -q 'executed=1 leveltime=1'; then
    printf 'PASS: --run-tics 1 headless exits 0 with TICK_LIMIT\n'
else
    printf 'FAIL: --run-tics 1 headless failed\n%s\n' "${m5_tic_out}" >&2
    FAILURES=$((FAILURES + 1))
fi

printf '\n== M4-07 release suites ==\n'
release_test_bin="${REPO_ROOT}/build/DoomPB-M4ReleaseTests"
release_integration_bin="${REPO_ROOT}/build/DoomPB-M4ReleaseIntegrationTests"
release_iwad_bin="${REPO_ROOT}/build/DoomPB-M4ReleaseIwadTests"
camera_sweep_bin="${REPO_ROOT}/build/DoomPB-M4CameraSweepIwadTests"
release_benchmark_bin="${REPO_ROOT}/build/DoomPB-M4ReleaseBenchmark"

"${BUILD_SCRIPT}" --check --release-test
release_unit_check_status=$?
CHECKS=$((CHECKS + 1))
if [ "${release_unit_check_status}" -eq 0 ]; then
    printf 'PASS: M4-07 release unit syntax check passes\n'
else
    printf 'FAIL: M4-07 release unit syntax check failed\n' >&2
    FAILURES=$((FAILURES + 1))
fi
"${BUILD_SCRIPT}" --release-test
release_unit_output="$("${release_test_bin}" 2>&1)"
release_unit_status=$?
CHECKS=$((CHECKS + 1))
if [ "${release_unit_status}" -eq 0 ] && printf '%s\n' "${release_unit_output}" | grep -q 'Cases: 40, assertions: 504, failures: 0'; then
    printf 'PASS: M4-07 MR4-01..MR4-40 unit suite runs 40 cases/504 assertions/0 failures\n'
else
    printf 'FAIL: M4-07 release unit suite failed\n%s\n' "${release_unit_output}" >&2
    FAILURES=$((FAILURES + 1))
fi

"${BUILD_SCRIPT}" --check --release-integration-test
release_integration_check_status=$?
CHECKS=$((CHECKS + 1))
if [ "${release_integration_check_status}" -eq 0 ]; then
    printf 'PASS: M4-07 release integration syntax check passes\n'
else
    printf 'FAIL: M4-07 release integration syntax check failed\n' >&2
    FAILURES=$((FAILURES + 1))
fi
"${BUILD_SCRIPT}" --release-integration-test
release_integration_output="$("${release_integration_bin}" 2>&1)"
release_integration_status=$?
CHECKS=$((CHECKS + 1))
if [ "${release_integration_status}" -eq 0 ] && printf '%s\n' "${release_integration_output}" | grep -q 'Cases: 4, assertions: 125, failures: 0'; then
    printf 'PASS: M4-07 MRI01..MRI04 synthetic integration runs 4 cases/125 assertions/0 failures\n'
else
    printf 'FAIL: M4-07 release integration failed\n%s\n' "${release_integration_output}" >&2
    FAILURES=$((FAILURES + 1))
fi

"${BUILD_SCRIPT}" --check --release-iwad-test
release_iwad_check_status=$?
CHECKS=$((CHECKS + 1))
if [ "${release_iwad_check_status}" -eq 0 ]; then
    printf 'PASS: M4-07 owner release syntax check passes\n'
else
    printf 'FAIL: M4-07 owner release syntax check failed\n' >&2
    FAILURES=$((FAILURES + 1))
fi
"${BUILD_SCRIPT}" --release-iwad-test
"${BUILD_SCRIPT}" --check --camera-sweep-iwad-test
camera_sweep_check_status=$?
CHECKS=$((CHECKS + 1))
if [ "${camera_sweep_check_status}" -eq 0 ]; then
    printf 'PASS: M4-07 camera sweep syntax check passes\n'
else
    printf 'FAIL: M4-07 camera sweep syntax check failed\n' >&2
    FAILURES=$((FAILURES + 1))
fi
"${BUILD_SCRIPT}" --camera-sweep-iwad-test
if [ -z "${IWAD_PATH}" ] || [ ! -f "${IWAD_PATH}" ]; then
    release_iwad_no_path="$("${release_iwad_bin}" 2>&1)"
    release_iwad_no_path_status=$?
    camera_sweep_no_path="$("${camera_sweep_bin}" 2>&1)"
    camera_sweep_no_path_status=$?
    CHECKS=$((CHECKS + 1))
    if [ "${release_iwad_no_path_status}" -eq 0 ] && [ "${camera_sweep_no_path_status}" -eq 0 ] &&
       printf '%s\n' "${release_iwad_no_path}" | grep -q 'NOT RUN' &&
       printf '%s\n' "${camera_sweep_no_path}" | grep -q 'NOT RUN'; then
        printf 'PASS: M4-07 optional owner harnesses report NOT RUN without a path\n'
    else
        printf 'FAIL: M4-07 optional harness NOT RUN contract failed\n' >&2
        FAILURES=$((FAILURES + 1))
    fi
else
    release_iwad_output="$("${release_iwad_bin}" "${IWAD_PATH}" 2>&1)"
    release_iwad_status=$?
    CHECKS=$((CHECKS + 1))
    if [ "${release_iwad_status}" -eq 0 ] && printf '%s\n' "${release_iwad_output}" | grep -Eq 'cases=6 assertions=[0-9]+ failures=0' &&
       printf '%s\n' "${release_iwad_output}" | grep -q 'D1 exact legacy hash 466B9729EBBE2C09 preserved' &&
       printf '%s\n' "${release_iwad_output}" | grep -q 'D4 exact legacy hash B13C89D757E4552B preserved' &&
       printf '%s\n' "${release_iwad_output}" | grep -q 'E1M6 h=\$40000000 replay 40 clamps matches raw PATCH count' &&
       printf '%s\n' "${release_iwad_output}" | grep -q 'E1M5 world fuzz 11, PSprite phase 11->48 with 2037 writes' &&
       printf '%s\n' "${release_iwad_output}" | grep -q 'ordered first-256 PSprite fuzz region equals independent replay' &&
       printf '%s\n' "${release_iwad_output}" | grep -q 'E3M6 raw=76 (LAVA4) t0=73 (LAVA1) t8=74 (LAVA2)' &&
       printf '%s\n' "${release_iwad_output}" | grep -q 'IWAD size=12408292 md5=c4fe9fd920207691a9f493668e0a2083'; then
        printf 'PASS: M4-07 MRR01..MRR06 owner release replay runs 6 cases/0 failures\n'
    else
        printf 'FAIL: M4-07 owner release replay failed\n%s\n' "${release_iwad_output}" >&2
        FAILURES=$((FAILURES + 1))
    fi
    camera_sweep_output="$("${camera_sweep_bin}" "${IWAD_PATH}" 2>&1)"
    camera_sweep_status=$?
    CHECKS=$((CHECKS + 1))
    if [ "${camera_sweep_status}" -eq 0 ] &&
       printf '%s\n' "${camera_sweep_output}" | grep -q 'scenarios=576 success=576 failed_tuples=0 selected_positions=72 repeat_equal=576' &&
       printf '%s\n' "${camera_sweep_output}" | grep -Eq 'cases=36 assertions=[0-9]+ failures=0'; then
        printf 'PASS: M4-07 interior camera sweep 576/576 selected tuples deterministic\n'
    else
        printf 'FAIL: M4-07 interior camera sweep failed\n%s\n' "${camera_sweep_output}" >&2
        FAILURES=$((FAILURES + 1))
    fi
fi

"${BUILD_SCRIPT}" --check --release-benchmark
release_benchmark_check_status=$?
CHECKS=$((CHECKS + 1))
if [ "${release_benchmark_check_status}" -eq 0 ]; then
    printf 'PASS: M4-07 release benchmark syntax check passes\n'
else
    printf 'FAIL: M4-07 release benchmark syntax check failed\n' >&2
    FAILURES=$((FAILURES + 1))
fi
"${BUILD_SCRIPT}" --release-benchmark
release_benchmark_output="$("${release_benchmark_bin}" 2>&1)"
release_benchmark_status=$?
CHECKS=$((CHECKS + 1))
if [ "${release_benchmark_status}" -eq 0 ] && printf '%s\n' "${release_benchmark_output}" | grep -q 'Cases: 1, assertions: 14, failures: 0' &&
   printf '%s\n' "${release_benchmark_output}" | grep -q 'BEN4 cold: warmups=2 measured=11' &&
   printf '%s\n' "${release_benchmark_output}" | grep -q 'BEN4 warm: warmups=20 measured=100' &&
   printf '%s\n' "${release_benchmark_output}" | grep -q 'BEN4 convert3x: warmups=20 measured=100'; then
    printf 'PASS: M4-07 BEN4-01 synthetic benchmark runs and records cold/warm/conversion timings\n'
else
    printf 'FAIL: M4-07 BEN4-01 benchmark failed\n%s\n' "${release_benchmark_output}" >&2
    FAILURES=$((FAILURES + 1))
fi

CHECKS=$((CHECKS + 1))
if printf '%s\n' "${help_output}" | grep -q -- '--frame-out'; then
    printf 'PASS: --help documents the M4-07 --frame-out option\n'
else
    printf 'FAIL: --help does not document --frame-out\n' >&2
    FAILURES=$((FAILURES + 1))
fi
frame_out_cli="${REPO_ROOT}/build/m4_07_frame_out_cli.bin"
rm -f "${frame_out_cli}"
check_case '--frame-out without arguments exits with 2' 2 '' --frame-out
check_case '--frame-out without a renderer mode exits with 2' 2 'valid only' --frame-out "${frame_out_cli}"
check_case '--frame-out with metadata command exits with 2' 2 'valid only' --dump-info --frame-out "${frame_out_cli}"
check_case '--frame-out with --show-title exits with 2' 2 'valid only' --show-title --frame-out "${frame_out_cli}"
check_case '--frame-out missing path exits with 2' 2 'requires an output path' --show-planes E1M1 --frame-out
check_case 'duplicate --frame-out exits with 2' 2 'duplicate' --show-planes E1M1 --frame-out "${frame_out_cli}" --frame-out "${frame_out_cli}.2"
check_case '--frame-out with invalid --leveltime combination exits with 2' 2 'valid only with' --show-walls E1M1 --frame-out "${frame_out_cli}" --leveltime 0
check_case '--frame-out with missing WAD exits with 1' 1 'Cannot open WAD' --iwad definitely-missing-doompb.wad --show-planes E1M1 --frame-out "${frame_out_cli}"
CHECKS=$((CHECKS + 1))
if [ ! -e "${frame_out_cli}" ]; then
    printf 'PASS: failed render does not create --frame-out file\n'
else
    printf 'FAIL: failed render created --frame-out file\n' >&2
    FAILURES=$((FAILURES + 1))
    rm -f "${frame_out_cli}"
fi


if [ -n "${IWAD_PATH}" ] && [ -f "${IWAD_PATH}" ]; then
    frame_out_owner="${REPO_ROOT}/build/m4 07 frame out cli.bin"
    rm -f "${frame_out_owner}"
    frame_out_output="$("${BIN}" --iwad "${IWAD_PATH}" --show-planes E1M1 --frame-out "${frame_out_owner}" 2>&1)"
    frame_out_status=$?
    CHECKS=$((CHECKS + 1))
    if [ "${frame_out_status}" -eq 0 ] && printf '%s\n' "${frame_out_output}" | grep -q 'Frame output: 64000 raw indexed palette bytes written' &&
       [ -f "${frame_out_owner}" ] && [ "$(wc -c < "${frame_out_owner}" | tr -d ' ')" = "64000" ]; then
        printf 'PASS: owner --frame-out show-planes writes exactly 64000 raw bytes without GUI\n'
    else
        printf 'FAIL: owner --frame-out show-planes failed\n%s\n' "${frame_out_output}" >&2
        FAILURES=$((FAILURES + 1))
    fi
    existing_output="$("${BIN}" --iwad "${IWAD_PATH}" --show-planes E1M1 --frame-out "${frame_out_owner}" 2>&1)"
    existing_status=$?
    CHECKS=$((CHECKS + 1))
    if [ "${existing_status}" -eq 1 ] && printf '%s\n' "${existing_output}" | grep -q 'already exists' &&
       [ "$(wc -c < "${frame_out_owner}" | tr -d ' ')" = "64000" ]; then
        printf 'PASS: owner --frame-out refuses existing destination and preserves 64000 bytes\n'
    else
        printf 'FAIL: owner --frame-out existing destination contract failed\n%s\n' "${existing_output}" >&2
        FAILURES=$((FAILURES + 1))
    fi
    rm -f "${frame_out_owner}"
fi

printf '\n'
if [ "${FAILURES}" -ne 0 ]; then
    printf '%s of %s checks failed.\n' "${FAILURES}" "${CHECKS}" >&2
    exit 1
fi

printf 'All %s checks passed.\n' "${CHECKS}"
exit 0
