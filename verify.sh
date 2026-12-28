#!/usr/bin/env bash
# Runs the commands the nvm agent skills tell an agent to run, and checks what happens.
# Uses a throwaway HOME so nothing outside it is touched.
export HOME="$(mktemp -d)"; cd "$HOME"; unset XDG_CONFIG_HOME NVM_DIR PREFIX NPM_CONFIG_PREFIX
FAILS=0
check() { local name="$1"; shift; if out="$(eval "$*" 2>&1)"; then echo "PASS  $name"; else FAILS=$((FAILS+1)); echo "FAIL  $name"; printf '%s\n' "$out" | tail -15 | sed 's/^/      /'; fi; }
URL=https://raw.githubusercontent.com/nvm-sh/nvm/v0.42.0/install.sh

echo "== install skill"
touch "$HOME/.bashrc" "$HOME/.profile"
check "install script (curl)"            'curl -o- $URL | PROFILE="$HOME/.bashrc" bash'
check "installer wrote the source lines" 'grep -q "nvm.sh" "$HOME/.bashrc"'
check "PROFILE=/dev/null skips edits"    ': > "$HOME/.profile"; NVM_DIR="$HOME/.nvm" PROFILE=/dev/null bash -c "curl -o- $URL | bash" && ! grep -q nvm.sh "$HOME/.profile"'
check "missing custom NVM_DIR is refused" '! (wget -qO- $URL | NVM_DIR="$HOME/absent/nvm" PROFILE=/dev/null bash)'
check "install script (wget)"            'mkdir -p "$HOME/w/nvm" && wget -qO- $URL | NVM_DIR="$HOME/w/nvm" PROFILE=/dev/null bash && test -s "$HOME/w/nvm/nvm.sh"'
check "git install + checkout tag"       'git clone -q https://github.com/nvm-sh/nvm.git "$HOME/gitnvm" && git -C "$HOME/gitnvm" checkout -q v0.42.0 && NVM_DIR="$HOME/gitnvm" bash -c ". \"$HOME/gitnvm/nvm.sh\" --no-use && command -v nvm"'
check "XDG_CONFIG_HOME changes location" 'mkdir -p "$HOME/xdg/nvm" && XDG_CONFIG_HOME="$HOME/xdg" PROFILE=/dev/null bash -c "curl -o- $URL | bash" && test -s "$HOME/xdg/nvm/nvm.sh"'

export NVM_DIR="$HOME/.nvm"; . "$NVM_DIR/nvm.sh" --no-use
check "command -v nvm prints nvm"        '[ "$(command -v nvm)" = nvm ]'
check "which nvm finds nothing"          '! which nvm'

echo "== workflows skill"
if [ -f /etc/alpine-release ]; then
  echo "(Alpine: using the unofficial-builds mirror, as the troubleshoot skill says)"
  export NVM_NODEJS_ORG_MIRROR=https://unofficial-builds.nodejs.org/download/release
fi
printf 'semver\n' > "$NVM_DIR/default-packages"
nvm install 22.11.0 >/dev/null 2>&1
check "install exact version"            '[ "$(node -v)" = v22.11.0 ]'
check "first install becomes default"    'nvm alias default | grep -q 22.11.0'
check "default-packages installed"       'npm ls -g --depth=0 | grep -q semver@'
check "install major (22)"               'nvm install 22 && node -v | grep -q "^v22\."'
check "install --lts"                    'nvm install --lts'
check "install node"                     'nvm install node'
check "use 22 / use --lts"               'nvm use 22 && node -v | grep -q "^v22\." && nvm use --lts'
check "alias default 22"                 'nvm alias default 22'
check "current"                          'nvm use 22.11.0 && [ "$(nvm current)" = v22.11.0 ]'
check "install --offline (cached)"       'nvm install --offline 22.11.0 && nvm install --offline --lts'
check "install -b"                       'nvm install -b 20'

mkdir "$HOME/proj" && cd "$HOME/proj"
check "no version and no .nvmrc: 127"    'for c in install use which; do nvm $c; [ $? -eq 127 ] || exit 1; done'
printf '22.11.0 # pinned\n' > .nvmrc
check ".nvmrc with comment: install/use/which" 'nvm install && [ "$(node -v)" = v22.11.0 ] && nvm use && nvm which | grep -q v22.11.0'
check "current ignores .nvmrc"           'nvm use 20 >/dev/null && nvm current | grep -q "^v20\."'
check "use --save writes .nvmrc"         'rm .nvmrc; nvm use --save 20 && grep -q 20 .nvmrc'
check "install --save writes .nvmrc"     'rm .nvmrc; nvm install --save 22.11.0 && grep -q 22.11.0 .nvmrc'
cd "$HOME"

check "ls / ls-remote --lts"             'nvm ls && nvm ls-remote --lts | tail -3'
check "version / version-remote / which" 'nvm version 22 && nvm version-remote 22 && nvm which 22'
check "run and exec"                     'nvm run 22 --version && nvm exec 22 npm --version'
check "--min filter"                     'list="$(nvm ls-remote --min=22)"; echo "$list" | grep -q "v22\." && ! echo "$list" | grep -q "v18\."'
check "--only filter"                    'nvm ls-remote --only=lts | grep "v22\."'
check "NVM_MIN / NVM_ONLY"               'NVM_MIN=22 NVM_ONLY=lts nvm ls-remote | grep "v22\."'
check "lts/* and lts/<name>"             'nvm version-remote "lts/*" && nvm version-remote lts/jod'
check "alias add and remove"             'nvm alias myapp 22.11.0 && nvm alias | grep myapp && nvm unalias myapp'
check "reinstall-packages-from=current"  'nvm use 22.11.0 && npm i -g cowsay && nvm install --reinstall-packages-from=current 20.18.0 && npm ls -g --depth=0 | grep cowsay'
check "reinstall-packages-from + latest-npm" 'nvm install --reinstall-packages-from=22.11.0 --latest-npm 24'
check "use 24 && reinstall-packages 22"  'nvm use 24 && nvm reinstall-packages 22'
check "install-latest-npm"               'nvm install-latest-npm'
check "--skip-default-packages"          'nvm install --skip-default-packages 18.20.4 && ! npm ls -g --depth=0 | grep -q semver@'
check "nvm-exec honours NODE_VERSION"    '[ "$(NODE_VERSION=22.11.0 "$NVM_DIR/nvm-exec" node -v)" = v22.11.0 ]'
check "NVM_BIN and NVM_INC set"          'nvm use 22.11.0 && test -d "$NVM_BIN" && test -n "$NVM_INC"'
check "uninstall"                        'nvm uninstall 18.20.4'
check "prune --dry-run removes nothing"  'n=$(ls "$NVM_DIR/versions/node" | wc -l); nvm prune --dry-run && [ $(ls "$NVM_DIR/versions/node" | wc -l) -eq $n ]'
check "cache dir / cache clear"          'nvm cache dir && nvm cache clear'
check "deactivate removes PATH entry"    'nvm use 22.11.0 && nvm deactivate && case "$PATH" in *"$NVM_DIR/versions"*) false;; esac'

echo "== troubleshoot skill"
nvm use 22.11.0 >/dev/null
echo 'prefix=/tmp/x' > "$HOME/.npmrc"
check "npmrc prefix gives an error"      'msg="$(nvm use 22.11.0 2>&1)"; rc=$?; [ $rc -ne 0 ] && printf %s "$msg" | grep -qi prefix'
check "use --delete-prefix fixes it"     'nvm use --delete-prefix 22.11.0 && ! grep -q "^prefix" "$HOME/.npmrc"'
rm -f "$HOME/.npmrc"
check "debug checklist"                  'command -v nvm && nvm --version && nvm current && nvm ls && { nvm debug 2>&1 || true; } | grep "nvm current"'
check "BASH_ENV in non-interactive bash" 'printf "export NVM_DIR=%s\n. %s/nvm.sh\n" "$NVM_DIR" "$NVM_DIR" > "$HOME/env.sh" && BASH_ENV="$HOME/env.sh" bash -c "nvm use 22.11.0 && node -v"'
check "unload"                           'nvm unload && ! command -v nvm'

echo; echo "$FAILS failed"; [ "$FAILS" -eq 0 ]
