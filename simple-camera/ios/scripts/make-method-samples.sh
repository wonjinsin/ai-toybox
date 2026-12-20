#!/bin/sh
# Makes the fixed pictures of the camera's method row: the same square of the test portrait, as
# shot and as classic corrects it now. Run it again after changing the classic recipe.
set -eu

cd "$(dirname "$0")/.."
portrait="SimpleCameraTests/Fixtures/portrait.jpg"
samples="SimpleCamera/Resources/MethodSamples"
# A folder of its own, so the photos in the local comparison set stay untouched.
work="$(mktemp -d)"
trap 'rm -r "$work"' EXIT
mkdir -p "$work/originals" "$samples"
cp "$portrait" "$work/originals/"
COMPARE_SET_DIR="$work" ./scripts/export-compare-set.sh

make_sample() {
  # The face fills the square, so the skin still shows at 56pt. 168 pixels are 56pt at 3x.
  sips -s format png -c 620 620 --cropOffset 400 350 "$1" --out "$2" >/dev/null
  sips -z 168 168 "$2" >/dev/null
  echo "made $2"
}

make_sample "$portrait" "$samples/method-off.png"
make_sample "$work/classic/portrait.jpg" "$samples/method-classic.png"
