#!/bin/bash

GREEN="\e[32m"
RED="\e[31m"
YELLOW="\e[33m"
NC="\e[0m"

print_info() { echo -e "${GREEN}[INFO]${NC} $1"; }
print_warn() { echo -e "${YELLOW}[ASK]${NC} $1"; }
print_error() { echo -e "${RED}[ERROR]${NC} $1"; }

if [ "$EUID" -ne 0 ]; then
    print_error "Запусти этот скрипт с правами root"
    exit 1
fi

setup_user() {
    while true; do
        print_warn "Хочешь создать нового пользователя с правами sudo? (y/n)"
        read -r choice
        
        if [[ "$choice" != "y" && "$choice" != "Y" ]]; then
            print_info "Пропускаем создание пользователя."
            break
        fi

        read -p "Введи имя нового пользователя: " username

        if id "$username" &>/dev/null; then
            print_error "Пользователь '$username' уже существует! Попробуй другое имя."
            continue 
        fi

        if useradd -m -s /bin/bash "$username"; then
            usermod -aG sudo "$username"
            print_info "Пользователь $username успешно создан и добавлен в sudo."
            print_info "Теперь задай пароль для нового пользователя:"

            passwd "$username"
            
            break  
        else
            print_error "Ошибка при создании пользователя. Попробуй еще раз."
        fi
    done
}

disable_root_ssh() {
    while true; do
        print_warn "Хочешь отключить прямой вход под root по SSH для безопасности? (y/n)"
        read -r choice
        
        if [[ "$choice" != "y" && "$choice" != "Y" ]]; then
            print_info "Пропускаем отключение root-доступа."
            break
        fi

        local sshd_config="/etc/ssh/sshd_config"
        if [ ! -f "$sshd_config" ]; then
            print_error "Файл конфигурации SSH не найден ($sshd_config)."
            break
        fi

        if grep -q "^#PermitRootLogin" "$sshd_config"; then
            sed -i 's/^#PermitRootLogin.*/PermitRootLogin no/' "$sshd_config"
        elif grep -q "^PermitRootLogin" "$sshd_config"; then
            sed -i 's/^PermitRootLogin.*/PermitRootLogin no/' "$sshd_config"
        else
            echo "PermitRootLogin no" >> "$sshd_config"
        fi

        if systemctl restart sshd || systemctl restart ssh; then
            print_info "Вход под root по SSH успешно отключен."
            break
        else
            print_error "Не удалось перезапустить службу SSH. Проверь конфигурацию."
        fi
    done
}

setup_firewall() {
    while true; do
        print_warn "Хочешь настроить базовый фаервол (UFW)? Закроет всё, кроме SSH, HTTP и HTTPS. (y/n)"
        read -r choice
        
        if [[ "$choice" != "y" && "$choice" != "Y" ]]; then
            print_info "Пропускаем настройку фаервола."
            break
        fi

        if apt update && apt install -y ufw; then
            ufw default deny incoming
            ufw default allow outgoing
            ufw allow ssh
            ufw allow 80/tcp
            ufw allow 443/tcp
            ufw --force enable
            print_info "Фаервол настроен и запущен."
            break
        else
            print_error "Ошибка при установке или настройке UFW. Повторить попытку? (y/n)"
            read -r retry
            [[ "$retry" != "y" ]] && break
        fi
    done
}

setup_base() {
    while true; do
        print_warn "Хочешь установить базовые утилиты (git, curl, htop, docker, nano)? (y/n)"
        read -r choice
        
        if [[ "$choice" != "y" && "$choice" != "Y" ]]; then
            print_info "Пропускаем установку."
            break
        fi

        if apt update && apt install -y curl git htop nano; then
            print_info "Установка..."
            if curl -fsSL https://get.docker.com -o get-docker.sh && sh get-docker.sh; then
                rm -f get-docker.sh
                print_info "Базовые утилиты успешно установлены."
                break
            else
                print_error "Ошибка при загрузке или установке Docker."
            fi
        else
            print_error "Ошибка при установке базовых пакетов."
        fi

        print_warn "Хочешь попробовать снова? (y/n)"
        read -r retry
        [[ "$retry" != "y" ]] && break
    done
}

clear
echo "========================================="
echo "              Vps-boostrap               "
echo "========================================="
echo ""

setup_user
echo ""
disable_root_ssh
echo ""
setup_firewall
echo ""
setup_docker

echo ""
print_info "Настройка сервера полностью завершена!"
