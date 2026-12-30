#!/usr/bin/env bash
# Builds release/tablescope-pasoe-<version>.zip, for installing TableScope on PASOE. It has the built app and the source of the
# backend, in the folders where build.xml expects them. It never contains a WAR, because that would include files that belong
# to Progress. Run `npm ci` in frontend/angular first.
set -euo pipefail
cd "$(dirname "$0")/.."

# The app is built from the files as they are, and the rest comes from the last commit. The zip must not mix the two
if [ -n "$(git status --porcelain)" ]; then
  echo "Commit or remove your changes first:" >&2
  git status --short >&2
  exit 1
fi

version=$(node -p 'require("./frontend/angular/package.json").version')
name="tablescope-pasoe-$version"
dist=frontend/angular/dist/tablescope

(cd frontend/angular && npm run build -- --base-href ./)

rm -rf "release/$name" "release/$name.zip"
mkdir -p "release/$name/$dist"

# Only committed files, so nothing from a local build or an OpenEdge installation gets in
git archive HEAD LICENSE THIRD-PARTY-NOTICES.md docs/api-contract.md docs/deploy-pasoe.md docs/product.md \
  backend/oeabl ':!backend/oeabl/.vscode' | tar -x -C "release/$name"
cp -R "$dist/." "release/$name/$dist"

cat > "release/$name/README.md" <<EOF
# TableScope $version for PASOE

To install it, follow [docs/deploy-pasoe.md](docs/deploy-pasoe.md). The app is already built, so go straight to \`proant\` in
step 3.

The project is at <https://github.com/similegian/TableScope>.
EOF

(cd release && zip -qrX "$name.zip" "$name")
rm -r "release/${name:?}"
echo "Built release/$name.zip"
