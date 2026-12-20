#!/bin/sh
# Makes the fixed pictures of the camera's method row: the same square of the sample photo, as
# shot and as each method corrects it now. Run it again after changing a recipe.
set -eu

cd "$(dirname "$0")/.."
photo="../design/assets/method-sample.jpg"
samples="SimpleCamera/Resources/MethodSamples"
# A folder of its own, so the photos in the local comparison set stay untouched.
work="$(mktemp -d)"
trap 'rm -r "$work"' EXIT
mkdir -p "$work/originals" "$samples"
cp "$photo" "$work/originals/"
COMPARE_SET_DIR="$work" ./scripts/export-compare-set.sh

make_sample() {
  # The face fills the square, so the skin still shows at 56pt. 168 pixels are 56pt at 3x.
  sips -s format png -c 304 304 --cropOffset 0 166 "$1" --out "$2" >/dev/null
  sips -z 168 168 "$2" >/dev/null
  echo "made $2"
}

make_sample "$photo" "$samples/method-off.png"
make_sample "$work/classic/method-sample.jpg" "$samples/method-classic.png"
make_sample "$work/bright/method-sample.jpg" "$samples/method-bright.png"
