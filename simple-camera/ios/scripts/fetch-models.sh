#!/bin/sh
# Downloads the two MediaPipe models into the app bundle folder.
# URLs pin a Hugging Face commit and each file is checked against its SHA-256,
# so a changed upstream file fails loudly instead of silently changing results.
set -eu

cd "$(dirname "$0")/.."
dest="SimpleCamera/Resources/Models"
mkdir -p "$dest"

fetch() {
  name="$1"
  url="$2"
  sha="$3"
  file="$dest/$name"
  if [ -f "$file" ] && echo "$sha  $file" | shasum -a 256 -c - >/dev/null 2>&1; then
    echo "ok      $name"
    return
  fi
  curl -fL --retry 3 -o "$file.part" "$url"
  if ! echo "$sha  $file.part" | shasum -a 256 -c - >/dev/null 2>&1; then
    rm -f "$file.part"
    echo "checksum mismatch: $name" >&2
    exit 1
  fi
  mv "$file.part" "$file"
  echo "fetched $name"
}

fetch face_landmarker.task \
  "https://huggingface.co/litert-community/MediaPipe-FaceLandmarker/resolve/cfb66f449dc5cb9f8dada3d52174d4cdae1c9ef1/face_landmarker.task" \
  64184e229b263107bc2b804c6625db1341ff2bb731874b0bcc2fe6544e0bc9ff

fetch selfie_multiclass_256x256.tflite \
  "https://huggingface.co/litert-community/MediaPipe-ImageSegmenter-Selfie-Multiclass/resolve/c7b7e9e0f1e73c10a12114379077b5257e60c25c/selfie_multiclass_256x256.tflite" \
  c6748b1253a99067ef71f7e26ca71096cd449baefa8f101900ea23016507e0e0
