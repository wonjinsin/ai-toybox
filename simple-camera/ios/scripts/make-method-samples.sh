#!/bin/sh
# Makes the fixed pictures of the camera's method row: the same square of the test portrait, as
# shot and as classic corrects it now. Run it again after changing the classic recipe.
set -eu

cd "$(dirname "$0")/.."
set_dir="../compare-set"
samples="SimpleCamera/Resources/MethodSamples"
mkdir -p "$set_dir/originals" "$samples"
cp SimpleCameraTests/Fixtures/portrait.jpg "$set_dir/originals/portrait.jpg"
./scripts/export-compare-set.sh

make_sample() {
  # The face fills the square, so the skin still shows at 56pt. 168 pixels are 56pt at 3x.
  sips -s format png -c 620 620 --cropOffset 400 350 "$1" --out "$2" >/dev/null
  sips -z 168 168 "$2" >/dev/null
  echo "made $2"
}

make_sample "$set_dir/originals/portrait.jpg" "$samples/method-off.png"
make_sample "$set_dir/classic/portrait.jpg" "$samples/method-classic.png"
