#!/usr/bin/env bash
# Instala os dotfiles: as configs em ~/.config viram links para esta pasta.
#
#   ./installation.sh             instala; pode ser executado de novo quando quiser
#   ./installation.sh --restore   desfaz a última instalação e devolve os backups
#
# O que já existia no lugar de um link vai para ~/.config/dotfiles_backup/backup_<data>/.
# Se algo falhar no meio, tudo volta a ficar como estava.

set -euo pipefail

# Diretórios base
DOTFILES_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd -P)"
TARGET_DIR="${HOME}/.config"
BACKUP_ROOT="${TARGET_DIR}/dotfiles_backup"
BACKUP_DIR="${BACKUP_ROOT}/backup_$(date +%Y%m%d_%H%M%S)"

# Programas que as configs abrem, com os nomes dos pacotes do Arch
PACKAGES=(
    hyprlock waybar rofi kitty zsh swaync awww
    ttf-jetbrains-mono-nerd adwaita-fonts
    imagemagick libnotify psmisc grim slurp wl-clipboard
    pulse-native-provider libpulse pavucontrol playerctl brightnessctl cava
    network-manager-applet blueman btop nwg-look nautilus firefox
)

# Cores para saída
GREEN='\033[0;32m'
BLUE='\033[0;34m'
YELLOW='\033[1;33m'
RED='\033[0;31m'
NC='\033[0m'

warn() { echo -e "${YELLOW}[AVISO]${NC} $*"; }

die() {
    echo -e "${RED}[ERRO]${NC} $*" >&2
    exit 1
}

# Também vale para links quebrados
exists() { [[ -e "$1" || -L "$1" ]]; }

install_packages() {
    local missing=() answer=n

    # Basta um dos dois compositores. Se não houver nenhum, instala os dois.
    if command -v sway >/dev/null || ! command -v Hyprland >/dev/null; then
        PACKAGES+=(sway swayidle)
    fi
    if command -v Hyprland >/dev/null || ! command -v sway >/dev/null; then
        PACKAGES+=(hyprland hypridle wireplumber)
    fi

    if ! command -v pacman >/dev/null; then
        warn "pacman não encontrado. Instale pela sua distribuição: ${PACKAGES[*]}"
        return
    fi

    # -T só lista o que falta, e aceita equivalentes (hyprland-git no lugar de hyprland)
    mapfile -t missing < <(pacman -T "${PACKAGES[@]}")
    if ((${#missing[@]} == 0)); then
        echo -e "${BLUE}[IGNORADO]${NC} Todos os programas já estão instalados."
        return
    fi

    echo -e "${YELLOW}[PACOTES]${NC} Faltam: ${missing[*]}"
    if [[ -t 0 ]]; then
        read -rp "Instalar agora? O pacman também vai atualizar o sistema. [S/n] " answer || answer=n
    fi
    if [[ -z "$answer" || "${answer,,}" == [sy]* ]] && sudo pacman -Syu --needed "${missing[@]}"; then
        return
    fi
    warn "Continuando sem eles. Para instalar depois:"
    echo "    sudo pacman -Syu --needed ${missing[*]}"
}

# Lista os caminhos, relativos a ~/.config, que viram links
list_items() {
    local path name
    for path in "${DOTFILES_DIR}"/*; do
        name="$(basename "$path")"
        case "$name" in
            README.md | LICENSE | installation.sh | screenshots) ;;
            # Nestas pastas ficam também arquivos seus e de outros programas, então só os
            # arquivos do repositório viram links. Os vazios não têm nada para instalar.
            bat | lazygit | slumber | xfce4 | xsettingsd)
                (cd "$DOTFILES_DIR" && find "$name" ! -type d -size +0)
                ;;
            *) echo "$name" ;;
        esac
    done
}

backed_up_count=0

link_item() {
    local item="$1"
    local source_path="${DOTFILES_DIR}/${item}" target_path="${TARGET_DIR}/${item}"

    if [[ "$(readlink -m "$target_path")" == "$(readlink -m "$source_path")" ]]; then
        echo -e "${BLUE}[IGNORADO]${NC} ${item} já está linkado."
        return
    fi

    # links.txt diz ao undo o que esta instalação mudou
    mkdir -p "$BACKUP_DIR"
    echo "$item" >> "${BACKUP_DIR}/links.txt"

    if exists "$target_path"; then
        echo -e "${YELLOW}[BACKUP]${NC} Movendo ${target_path} para ${BACKUP_DIR}/"
        mkdir -p "$(dirname "${BACKUP_DIR}/${item}")"
        mv -T "$target_path" "${BACKUP_DIR}/${item}"
        backed_up_count=$((backed_up_count + 1))
    fi

    echo -e "${GREEN}[LINK]${NC} Linkando ${item} -> ${target_path}"
    mkdir -p "$(dirname "$target_path")"
    ln -s "$source_path" "$target_path"
}

# Desfaz a instalação registrada numa pasta de backup: tira os links e devolve o que havia antes.
# Falha se algum backup não pôde ser devolvido.
undo() {
    local dir="$1" items item target_path left=()

    # Os backups de versões antigas deste script não têm links.txt, só as pastas
    items="$(cat "${dir}/links.txt" 2>/dev/null || ls -A "$dir")"

    while IFS= read -r item; do
        [[ -n "$item" ]] || continue
        target_path="${TARGET_DIR}/${item}"
        # Só tira links nossos, ou que não levam a lugar nenhum (se os dotfiles mudaram de pasta)
        if [[ -L "$target_path" ]] &&
            [[ ! -e "$target_path" || "$(readlink "$target_path")" == "${DOTFILES_DIR}/${item}" ]]; then
            rm "$target_path" || true
            # e as pastas que só existiam por causa deles
            (cd "$TARGET_DIR" && rmdir -p "$(dirname "$item")" 2>/dev/null) || true
        fi

        exists "${dir}/${item}" || continue
        if exists "$target_path"; then
            warn "${target_path} já existe; o backup continua em ${dir}/${item}"
            left+=("$item")
        elif mkdir -p "$(dirname "$target_path")" && mv -T "${dir}/${item}" "$target_path"; then
            echo -e "${GREEN}[RESTAURADO]${NC} ${target_path}"
        else
            left+=("$item")
        fi
    done <<< "$items"

    if ((${#left[@]})); then
        printf '%s\n' "${left[@]}" > "${dir}/links.txt"
        return 1
    fi
    rm -f "${dir}/links.txt"
    find "$dir" -type d -empty -delete
    rmdir "$BACKUP_ROOT" 2>/dev/null || true
}

restore() {
    local backups=()
    mapfile -t backups < <(find "$BACKUP_ROOT" -mindepth 1 -maxdepth 1 -name 'backup_*' 2>/dev/null | sort)
    ((${#backups[@]})) || die "Nenhuma instalação para desfazer em ${BACKUP_ROOT}."

    echo -e "${BLUE}==> Desfazendo a instalação registrada em ${backups[-1]}...${NC}"
    undo "${backups[-1]}"
    if ((${#backups[@]} > 1)); then
        echo "Há backups mais antigos. Execute de novo para voltar mais uma instalação."
    fi
}

rollback() {
    local status=$?
    trap '' HUP INT PIPE TERM
    if ((status)) && [[ -d "$BACKUP_DIR" ]]; then
        echo -e "\n${RED}[ERRO]${NC} A instalação falhou. Voltando ao que era antes..." >&2
        undo "$BACKUP_DIR" || true
    fi
}

[[ -x "${DOTFILES_DIR}/themes/theme.sh" ]] ||
    die "${DOTFILES_DIR}/themes/theme.sh não encontrado ou sem permissão de execução."
((EUID)) || die "Execute como seu usuário, sem sudo. A senha só é pedida para instalar pacotes."

case "${1:-}" in
    "") ;;
    --restore)
        restore
        exit
        ;;
    *) die "Opção desconhecida: $1. Uso: ./installation.sh [--restore]" ;;
esac

echo -e "${BLUE}==> Iniciando a instalação dos dotfiles...${NC}"

# 1. Instalar os programas que faltam
install_packages

# 2. Criar links simbólicos para as pastas/arquivos do repositório
echo -e "\n${BLUE}==> Linkando as configurações...${NC}"

if [[ "$DOTFILES_DIR" -ef "$TARGET_DIR" ]]; then
    echo -e "${BLUE}[IGNORADO]${NC} O repositório já é o próprio ${TARGET_DIR}."
else
    trap rollback EXIT
    trap 'exit 1' HUP INT PIPE TERM

    # Kitty, Sway, Waybar, hyprlock e bat procuram o tema em ../theme a partir do arquivo real, ou
    # seja, dentro desta pasta. Os outros procuram em ~/.config/theme, que por isso é um link.
    mkdir -p "${DOTFILES_DIR}/theme"

    # Versões antigas deste script deixavam a escolha de tema só em ~/.config/theme
    if [[ ! -e "${DOTFILES_DIR}/theme/current" &&
        "$(readlink "${TARGET_DIR}/theme/current")" == ../themes/colorSchemes/* ]]; then
        cp -a "${TARGET_DIR}/theme/." "${DOTFILES_DIR}/theme/"
    fi

    mapfile -t items < <(list_items)
    for item in "${items[@]}"; do
        if [[ "${DOTFILES_DIR}/" == "$(readlink -m "${TARGET_DIR}/${item}")/"* ]]; then
            die "Este repositório está em ${TARGET_DIR}/${item}, que faz parte da instalação. Mova-o para outro lugar, como ~/MyDotfiles."
        fi
    done
    for item in "${items[@]}"; do
        link_item "$item"
    done
fi

# 3. Criar os ponteiros locais (não versionados) para tema, wallpaper e layout
echo -e "\n${BLUE}==> Inicializando ponteiros de tema...${NC}"
"${TARGET_DIR}/themes/theme.sh" init

# Os scripts de captura de tela salvam aqui
mkdir -p "${HOME}/Pictures/Screenshots" || true

if ((backed_up_count)); then
    echo -e "\n${GREEN}✔ Instalação concluída!${NC}"
    echo -e "${YELLOW}📦 Backups salvos em:${NC} ${BACKUP_DIR}"
    echo "   Para desfazer: ${DOTFILES_DIR}/installation.sh --restore"
else
    echo -e "\n${GREEN}✔ Instalação concluída sem necessidade de backups.${NC}"
fi
if [[ ! "$DOTFILES_DIR" -ef "$TARGET_DIR" ]]; then
    echo "Mantenha a pasta ${DOTFILES_DIR}: as configs são links para ela."
fi
echo
echo "Saia da sessão e entre no Sway ou no Hyprland. Alt+Shift+C (Sway) ou Super+Shift+C (Hyprland)"
echo "troca o tema. Teclado (pt) e monitores se ajustam em sway/modules/ e hypr/hyprland/."
