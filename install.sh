#!/usr/bin/env bash
# swrneko // dots-next — установка на Arch Linux
#
#   git clone https://github.com/swrneko/dots-next.git && cd dots-next && ./install.sh
#
# Скрипт можно запускать сколько угодно раз: и на чистой системе, и после старой
# версии, которая упала или поставила конфиги частично. Перед заменой всё
# складывается в ~/dotfiles_backup/<дата>, и ничего не удаляется безвозвратно.
#
# Флаги: -y, --yes — не спрашивать подтверждение.

# Запустили через sh — перезапускаемся в bash, дальше идут его конструкции.
[ -n "${BASH_VERSION:-}" ] || exec bash "$0" "$@"

set -euo pipefail

DOTS="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
STAMP="$(date +%Y%m%d-%H%M%S)"
BACKUP="$HOME/dotfiles_backup/$STAMP"
CFG="${XDG_CONFIG_HOME:-$HOME/.config}"
# Noctalia 5 сначала смотрит на свои переменные, потом на XDG.
N_CONFIG="${NOCTALIA_CONFIG_HOME:-$CFG}/noctalia"
N_STATE="${NOCTALIA_STATE_HOME:-${XDG_STATE_HOME:-$HOME/.local/state}}/noctalia"

YES=0
for arg in "$@"; do
  case "$arg" in
    -y|--yes) YES=1 ;;
    *) printf 'Неизвестный флаг: %s\n' "$arg" >&2; exit 2 ;;
  esac
done

WARNINGS=()
STEP="подготовка"
FINISHED=0
SUDO_PID=""
TMP_DIR=""

c() { printf '\e[1;35m[dots]\e[0m %s\n' "$*"; }
warn() { printf '\e[1;33m[dots]\e[0m %s\n' "$*"; WARNINGS+=("$*"); }
die() { printf '\e[1;31m[dots]\e[0m %s\n' "$*" >&2; exit 1; }
ask() { local a=""; read -rp "$(printf '\e[1;36m[dots]\e[0m %s [y/N] ' "$1")" a || true; [[ "$a" =~ ^[YyДд]$ ]]; }
installed() { pacman -Qq "$1" >/dev/null 2>&1; }

on_exit() {
  local rc=$?
  if [[ -n "$SUDO_PID" ]]; then kill "$SUDO_PID" 2>/dev/null || true; fi
  if [[ -n "$TMP_DIR" ]]; then rm -rf "$TMP_DIR" || true; fi
  if [[ $FINISHED -eq 0 && $rc -ne 0 ]]; then
    printf '\e[1;31m[dots]\e[0m Остановился на шаге: %s. Исправь причину выше и запусти ./install.sh ещё раз — это безопасно.\n' "$STEP" >&2
    if [[ -d "$BACKUP" ]]; then
      printf '\e[1;31m[dots]\e[0m Старые конфиги лежат в %s\n' "$BACKUP" >&2
    fi
  fi
}
trap on_exit EXIT

# ---------- Проверки до любых изменений ----------
[[ $EUID -eq 0 ]] && die "Не запускай от root. Запусти от своего пользователя, sudo спросится сам."
command -v pacman >/dev/null || die "Это не Arch (нет pacman)."
command -v sudo >/dev/null || die "Нет sudo. Поставь его и добавь пользователя в группу wheel."

for f in hypr-lua/hyprland.lua hypr-lua/noctalia.lua hypr-lua/liquid-glass.lua hypr-conf/hyprland.conf kitty/kitty.conf kitty/themes/noctalia.conf noctalia/config.toml wallpapers/honkai-star-rail.jpg src/liquid-glass; do
  [[ -f "$DOTS/$f" ]] || die "В папке репозитория нет $f. Склонируй его заново."
done

[[ -e /var/lib/pacman/db.lck ]] && die "pacman занят другим процессом. Если его нет, удали /var/lib/pacman/db.lck и запусти снова."

free_kb="$(df -Pk "$HOME" | awk 'NR==2 {print $4}')"
if [[ -n "$free_kb" && "$free_kb" -lt 3145728 ]]; then
  warn "Свободно меньше 3 ГБ, пакетам может не хватить места."
fi

if [[ $YES -eq 0 && -t 0 ]]; then
  c "Будут заменены конфиги Hyprland, Kitty и Noctalia. Старые сохранятся в $BACKUP"
  read -rp "$(printf '\e[1;36m[dots]\e[0m Продолжить? [Y/n] ')" reply || true
  [[ "${reply:-y}" =~ ^[YyДд]$ ]] || { FINISHED=1; c "Отменено, ничего не менял."; exit 0; }
fi

sudo -v || die "Не получилось получить sudo. Пользователь должен быть в группе wheel."
# Обновление может идти долго, не даём sudo протухнуть посреди установки.
( while sleep 50; do sudo -n true 2>/dev/null || exit 0; done ) >/dev/null 2>&1 &
SUDO_PID=$!

# ---------- 1. Старая Noctalia 4 ----------
STEP="удаление Noctalia 4"
if command -v qs >/dev/null && pgrep -x qs >/dev/null 2>&1; then
  qs -c noctalia-shell kill >/dev/null 2>&1 || true
fi

old_shell=()
for p in noctalia-legacy-v4 noctalia-qs-legacy-v4 noctalia-shell noctalia-shell-git noctalia-qs; do
  if installed "$p"; then old_shell+=("$p"); fi
done
if [[ ${#old_shell[@]} -gt 0 ]]; then
  c "Убираю старую Noctalia: ${old_shell[*]}"
  if ! sudo pacman -Rns --noconfirm "${old_shell[@]}"; then
    warn "Не смог удалить ${old_shell[*]}. Это не мешает: конфиг запускает новую версию. Удалить можно вручную."
  fi
fi

# ---------- 2. Пакеты из репозиториев ----------
STEP="установка пакетов"
PKGS=(
  hyprland
  xdg-desktop-portal-hyprland xdg-desktop-portal-gtk
  xorg-xwayland xorg-xrdb
  grim wl-clipboard
  playerctl pipewire wireplumber
  kitty nemo btop ttf-jetbrains-mono-nerd
  noctalia
  jq
  git base-devel pciutils
)
# pipewire-pulse конфликтует с PulseAudio, а --noconfirm в этом случае валит
# всю транзакцию. Звук PulseAudio не трогаем.
if installed pulseaudio; then
  warn "Стоит PulseAudio, pipewire-pulse не ставлю. Если нужен PipeWire — замени его сам."
else
  PKGS+=(pipewire-pulse)
fi

# pacman -T учитывает provides: hyprland-git или noctalia-git не будут заменены
# и не дадут конфликт.
to_install=()
for p in "${PKGS[@]}"; do
  if [[ -n "$(pacman -T "$p" 2>/dev/null)" ]]; then to_install+=("$p"); fi
done

c "Обновляю ключи и систему (Arch не поддерживает частичные обновления)..."
sudo pacman -Sy --needed --noconfirm archlinux-keyring \
  || die "pacman не смог обновить базы. Проверь интернет и зеркала в /etc/pacman.d/mirrorlist."
sudo pacman -Su --needed --noconfirm "${to_install[@]}" \
  || die "pacman не смог поставить пакеты. Причина в его сообщении выше."

command -v noctalia >/dev/null || die "После установки нет команды noctalia."
c "Noctalia: $(noctalia --version 2>/dev/null | head -1 || echo 'версия неизвестна')"

# ---------- 3. Бэкап ----------
STEP="бэкап"
if pgrep -x noctalia >/dev/null 2>&1; then
  pkill -x noctalia || true
  sleep 1
fi

c "Бэкаплю старые конфиги в $BACKUP"
mkdir -p "$BACKUP"
for d in "$CFG/hypr" "$CFG/kitty" "$N_CONFIG"; do
  if [[ -e "$d" ]]; then cp -aL "$d" "$BACKUP/"; fi
done
if [[ -f "$N_STATE/settings.toml" ]]; then
  mkdir -p "$BACKUP/noctalia-state"
  cp -aL "$N_STATE/settings.toml" "$BACKUP/noctalia-state/"
fi

# ---------- 4. Конфиги ----------
STEP="копирование конфигов"
mkdir -p "$CFG/hypr" "$CFG/kitty" "$N_STATE"

ver="$(Hyprland --version 2>/dev/null | grep -oE '[0-9]+\.[0-9]+' | head -1 || true)"
minor="${ver#*.}"
rm -f "$CFG/hypr/hyprland.lua" "$CFG/hypr/hyprland.conf"
if [[ -n "$ver" && "${ver%%.*}" -eq 0 && "$minor" -lt 55 ]]; then
  c "Hyprland $ver (< 0.55) — ставлю hyprland.conf"
  cp "$DOTS/hypr-conf/hyprland.conf" "$CFG/hypr/"
  MODE=conf
else
  c "Hyprland ${ver:-?} — ставлю hyprland.lua"
  cp "$DOTS/hypr-lua/hyprland.lua" "$CFG/hypr/"
  cp "$DOTS/hypr-lua/noctalia.lua" "$CFG/hypr/"
  cp "$DOTS/hypr-lua/liquid-glass.lua" "$CFG/hypr/"
  MODE=lua
fi

cp "$DOTS/kitty/kitty.conf" "$CFG/kitty/kitty.conf"
mkdir -p "$CFG/kitty/themes"
cp "$DOTS/kitty/themes/noctalia.conf" "$CFG/kitty/themes/noctalia.conf"

# Переключатель liquid glass: ~/.local/bin/liquid-glass on|off|status.
mkdir -p "$HOME/.local/bin"
if [[ -f "$HOME/.local/bin/hyprglass-toggle" ]]; then
  cp -a "$HOME/.local/bin/hyprglass-toggle" "$BACKUP/"
  rm -f "$HOME/.local/bin/hyprglass-toggle"
fi
cp "$DOTS/src/liquid-glass" "$HOME/.local/bin/liquid-glass"
chmod +x "$HOME/.local/bin/liquid-glass"
cp "$DOTS/src/cursor-theme" "$HOME/.local/bin/cursor-theme"
chmod +x "$HOME/.local/bin/cursor-theme"

# Kitty находит шрифт только по точному имени семейства, а у пакета оно зависит
# от версии: `fc-list` выдаёт либо `JetBrainsMono Nerd Font,JetBrainsMono NF`,
# либо `... NFM` (Mono). Берём то, что реально установлено, без установки
# ничего не меняем — тогда Kitty покажет только предупреждение.
if command -v fc-match >/dev/null; then
  font_family="$(fc-match -f '%{family}\n' "JetBrainsMono Nerd Font" 2>/dev/null | head -1 | cut -d, -f1)"
  if [[ -n "$font_family" ]]; then
    sed -i "s|^font_family .*|font_family      family=\"$font_family\"|" "$CFG/kitty/kitty.conf"
    c "Шрифт Kitty: $font_family"
  fi
fi

# Noctalia склеивает все *.toml из этой папки, поэтому остатки прошлых запусков
# убираем целиком (копия уже в бэкапе).
rm -rf "$N_CONFIG"
mkdir -p "$N_CONFIG"
cp "$DOTS/noctalia/config.toml" "$N_CONFIG/config.toml"

# Обои. Путь абсолютный, поэтому пишем его в отдельный файл, а не в config.toml.
WALL_DIR="$HOME/Pictures/wallpapers"
mkdir -p "$WALL_DIR"
cp "$DOTS/wallpapers/honkai-star-rail.jpg" "$WALL_DIR/"
cat > "$N_CONFIG/wallpaper.toml" <<EOF
# Создано install.sh. Обои меняются в настройках Noctalia, этот файл можно не трогать.
[wallpaper]
directory = "$WALL_DIR"

    [wallpaper.default]
    path = "$WALL_DIR/honkai-star-rail.jpg"
EOF

# settings.toml приоритетнее config.toml: если оставить его, тема и панель из
# репозитория молча не применятся.
rm -f "$N_STATE/settings.toml"
# Без этого файла при первом запуске откроется мастер настройки.
touch "$N_STATE/.setup-complete"
# Палитра скачивается с api.noctalia.dev. Кладём копию, чтобы тема работала без него.
if [[ -d "$DOTS/noctalia/community-palettes" ]]; then
  mkdir -p "$N_STATE/community-palettes"
  cp "$DOTS"/noctalia/community-palettes/*.json "$N_STATE/community-palettes/"
fi

if lspci 2>/dev/null | grep -qiE '(vga|3d).*nvidia'; then
  warn "Нашёл NVIDIA — включил фиксы в конфиге. Драйвер (nvidia-open) ставь сам, если ещё не стоит."
  if [[ $MODE == lua ]]; then
    sed -i 's/^\(\s*nvidia\s*=\s*\)false/\1true/' "$CFG/hypr/hyprland.lua"
  else
    sed -i '/NVIDIA FIXES/,/^$/ s/^# *env/env/' "$CFG/hypr/hyprland.conf"
  fi
fi

# Валидатор возвращает 0 и при предупреждениях, поэтому смотрим ещё и на текст.
STEP="проверка конфигов"
if ! validate_out="$(noctalia config validate 2>&1)" || grep -q 'warning(s)' <<<"$validate_out"; then
  warn "Noctalia нашла проблемы в конфиге. Подробности: noctalia config validate"
fi

# ---------- 5. Необязательное из AUR ----------
# Идёт после конфигов: AUR и GitHub бывают недоступны, рабочий стол от этого
# зависеть не должен.
STEP="AUR"
AUR=""
if command -v paru >/dev/null && paru --version >/dev/null 2>&1; then AUR=paru
elif command -v yay >/dev/null && yay --version >/dev/null 2>&1; then AUR=yay
fi

install_yay() {
  TMP_DIR="$(mktemp -d)"
  git clone --depth=1 https://aur.archlinux.org/yay-bin.git "$TMP_DIR/yay-bin" \
    && (cd "$TMP_DIR/yay-bin" && makepkg -si --noconfirm)
}

if [[ -n "$(pacman -T zen-browser-bin 2>/dev/null)" ]] && ! command -v zen-browser >/dev/null; then
  if [[ -z "$AUR" ]]; then
    c "AUR-хелпера нет или он сломан после обновления, ставлю yay..."
    if install_yay; then AUR=yay; fi
  fi
  if [[ -z "$AUR" ]]; then
    warn "Не смог поставить yay (AUR недоступен?). Zen Browser не установлен, остальное на месте."
  else
    c "Ставлю Zen Browser через $AUR..."
    aur_flags=(-S --needed --noconfirm)
    if [[ $AUR == paru ]]; then aur_flags+=(--skipreview); fi
    if ! "$AUR" "${aur_flags[@]}" zen-browser-bin; then
      warn "Zen Browser не поставился. Потом можно так: $AUR -S zen-browser-bin"
    fi
  fi
fi

# ---------- 6. Автозапуск Hyprland ----------
STEP="автозапуск"
if systemctl is-enabled --quiet ly@tty2.service 2>/dev/null || systemctl is-enabled --quiet ly.service 2>/dev/null || systemctl is-enabled --quiet display-manager.service 2>/dev/null; then
  c "Нашёл дисплей-менеджер — просто выбери сессию Hyprland на экране логина."
else
  case "${SHELL:-}" in
    */zsh) profile="$HOME/.zprofile" ;;
    *)     profile="$HOME/.bash_profile" ;;
  esac
  old_line='[ -z "$WAYLAND_DISPLAY" ] && [ "$(tty)" = /dev/tty1 ] && exec Hyprland'
  line='[ -z "$WAYLAND_DISPLAY" ] && [ "$(tty)" = /dev/tty1 ] && exec start-hyprland'
  if grep -qxF "$line" "$profile" 2>/dev/null; then
    :
  elif grep -qxF "$old_line" "$profile" 2>/dev/null; then
    cp -a "$profile" "$BACKUP/"
    tmp_profile="$(mktemp)"
    while IFS= read -r l || [[ -n "$l" ]]; do
      if [[ "$l" == "$old_line" ]]; then printf '%s\n' "$line"; else printf '%s\n' "$l"; fi
    done < "$profile" > "$tmp_profile"
    cat "$tmp_profile" > "$profile"
    rm -f "$tmp_profile"
  elif ask "Запускать Hyprland автоматически после логина в tty1?"; then
    echo "$line" >> "$profile"
  fi
fi

# ---------- 7. Если запустили из живой сессии ----------
STEP="перезапуск сессии"
if [[ -n "${HYPRLAND_INSTANCE_SIGNATURE:-}" ]] && command -v hyprctl >/dev/null; then
  hyprctl reload >/dev/null 2>&1 || true

  # Монитора нет в шаблоне конфига (там preferred/auto), поэтому ставим
  # разрешение, которое реально выдаёт EDID: иначе Hyprland откатится
  # на дефолтные 1920x1080@60 и герцовка потеряется.
  if command -v jq >/dev/null && [[ $MODE == lua ]]; then
    out="$(hyprctl -j monitors 2>/dev/null | jq -r '.[] | select(.focused) | .name' 2>/dev/null | head -1)"
    # Берём режимы, начинающиеся с текущей ширины, и среди них — максимальную
    # частоту: availableModes кончается на 640x480@59, поэтому брать last нельзя.
    mode="$(hyprctl -j monitors 2>/dev/null | jq -r --argjson w "$(hyprctl -j monitors 2>/dev/null | jq -r '.[] | select(.focused) | .width')" '
      .[] | select(.focused) | [.availableModes[] | select(startswith(($w|tostring) + "x"))]
      | map({m: ., hz: (capture("(?<hz>[0-9.]+)Hz$").hz | tonumber)})
      | max_by(.hz) | .m' 2>/dev/null)"
    if [[ -n "$out" && -n "$mode" && "$mode" != "null" ]]; then
      hyprctl dispatch -- "hl.monitor({ output = \"$out\", mode = \"$mode\", position = \"0x0\", scale = 1 })" >/dev/null 2>&1 \
        && c "Монитор $out: поставил $mode (как в EDID)."
    fi
  fi

  timeout 15 noctalia -d >/dev/null 2>&1 || warn "Noctalia не запустилась сама, перелогинься."
fi

FINISHED=1
c "Готово! Перелогинься (или набери start-hyprland)."
c "Экран блокировки — Noctalia: SUPER + SHIFT + CTRL + L."
c "Монитор по умолчанию auto — при желании зафиксируй его в ~/.config/hypr (hyprctl monitors)."
c "Шрифт Inter для Noctalia в репозиториях не упакован: положи ttf в ~/.local/share/fonts/Inter и fc-cache -f."
c "dynamic-cursors: сборка в ~/.local/src/hypr-dynamic-cursors; без неё эффекта нет, но конфиг работает."
c "Старые конфиги: $BACKUP"
if [[ ${#WARNINGS[@]} -gt 0 ]]; then
  printf '\n'
  c "На что обратить внимание:"
  for w in "${WARNINGS[@]}"; do printf '  - %s\n' "$w"; done
fi
