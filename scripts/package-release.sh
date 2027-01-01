#!/usr/bin/env bash
# Builds three files in release/, with everything in the folders where the build.xml files expect it:
# - tablescope-pasoe-<version>.zip, for installing TableScope on PASOE: the built web app and the source of the backend. It never
#   contains a WAR, because that would include files that belong to Progress.
# - tablescope-oenetgui-<version>.zip: the source of the Windows app. GitHub has no OpenEdge to compile it.
# - tablescope-java-<version>.zip: the Java server, ready to run, with the built web app. It contains no JDBC driver, because they
#   belong to others.
# Run `npm ci` in frontend/angular first. It also needs Maven and Java 17 or later.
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

name="tablescope-oenetgui-$version"
rm -rf "release/$name" "release/$name.zip"
mkdir -p "release/$name"

# package.json is only there for the version
git archive HEAD LICENSE docs/api-contract.md docs/deploy-pasoe.md docs/product.md 'assets/screenshot-gui-*' frontend/oenetgui \
  ':!frontend/oenetgui/test' backend/oeabl/src/api backend/oeabl/src/data frontend/angular/package.json | tar -x -C "release/$name"

cat > "release/$name/README.md" <<EOF
# TableScope $version for Windows

To build and start it, follow [frontend/oenetgui/README.md](frontend/oenetgui/README.md).

The project is at <https://github.com/similegian/TableScope>.
EOF

(cd release && zip -qrX "$name.zip" "$name")
rm -r "release/${name:?}"
echo "Built release/$name.zip"

name="tablescope-java-$version"
# clean, so that no class of an older build gets in. The tests are part of the checks, not of this
(cd backend/java && mvn --batch-mode --no-transfer-progress clean package -DskipTests)

rm -rf "release/$name" "release/$name.zip"
mkdir -p "release/$name/drivers"

git archive HEAD LICENSE THIRD-PARTY-NOTICES.md docs/install-java.md | tar -x -C "release/$name"
cp backend/java/target/tablescope.jar backend/java/tablescope.example.properties "$dist/3rdpartylicenses.txt" "release/$name"
cp -R "$dist/browser" "release/$name/app"

cat > "release/$name/README.md" <<EOF
# TableScope $version: Java server

To install it, follow [docs/install-java.md](docs/install-java.md).

The project is at <https://github.com/similegian/TableScope>.
EOF

(cd release && zip -qrX "$name.zip" "$name")
rm -r "release/${name:?}"
echo "Built release/$name.zip"
