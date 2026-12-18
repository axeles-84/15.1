# ☁️ Terraform: Yandex Cloud — публичная и приватная подсети с NAT-инстансом

[![Terraform](https://img.shields.io/badge/Terraform-%3E%3D1.3-7B42BC?logo=terraform&logoColor=white)](https://www.terraform.io/)
[![Yandex Cloud](https://img.shields.io/badge/Yandex%20Cloud-provider%20%3E%3D0.100-5282FF?logo=yandexcloud&logoColor=white)](https://cloud.yandex.ru/)

Учебный проект по развёртыванию изолированной сетевой инфраструктуры в Yandex Cloud с помощью Terraform. В рамках задания создаются публичная и приватная подсети, NAT-инстанс для выхода в интернет из приватного сегмента и две виртуальные машины для проверки связности.

---

## 📑 Содержание

- [Архитектура](#-архитектура)
- [Структура репозитория](#-структура-репозитория)
- [Конфигурация Terraform](#-конфигурация-terraform)
  - [providers.tf](#providerstf)
  - [variables.tf](#variablestf)
  - [vpc.tf](#vpctf)
  - [nat_instance.tf](#nat_instancetf)
  - [route_table.tf](#route_tabletf)
  - [vms.tf](#vmstf)
  - [outputs.tf](#outputstf)
  - [terraform.tfvars](#terraformtfvars)
- [Развёртывание](#-развёртывание)
- [Проверка](#-проверка)
- [Удаление инфраструктуры](#-удаление-инфраструктуры)
- [Примечания](#-примечания)

---

## 🏗️ Архитектура

```text
VPC (main-vpc)
├── public  (192.168.10.0/24)
│   ├── NAT-инстанс  — 192.168.10.254 (выход в интернет для private)
│   └── public-vm   — с внешним IP (точка входа)
└── private (192.168.20.0/24)
    ├── private-vm  — только внутренний IP
    └── route table: 0.0.0.0/0 → 192.168.10.254
```

**Как это работает:** трафик из приватной подсети по маршруту `0.0.0.0/0` направляется на NAT-инстанс, который находится в публичной подсети и имеет внешний IP. Таким образом `private-vm` получает доступ в интернет, оставаясь недоступной извне.

---

## 📂 Структура репозитория

| Файл | Назначение |
|---|---|
| `providers.tf` | Провайдер `yandex-cloud/yandex` и аутентификация через сервисный аккаунт |
| `variables.tf` | Входные переменные: `cloud_id`, `folder_id`, зона, SSH-пользователь |
| `vpc.tf` | VPC-сеть, подсети `public` и `private`, группа безопасности для NAT |
| `nat_instance.tf` | NAT-инстанс с фиксированным IP `192.168.10.254` |
| `route_table.tf` | Таблица маршрутов для приватной подсети |
| `vms.tf` | `public-vm` (с внешним IP) и `private-vm` (внутренний IP) |
| `outputs.tf` | Вывод внешних и внутренних IP-адресов |
| `terraform.tfvars` | Значения `cloud_id` и `folder_id` |
| `1.PNG`, `2.PNG`, `3.PNG` | Скриншоты проверки связности |

---

## ⚙️ Конфигурация Terraform

### `providers.tf`

```hcl
terraform {
  required_providers {
    yandex = {
      source  = "yandex-cloud/yandex"
      version = ">= 0.100"
    }
  }
  required_version = ">= 1.3"
}

provider "yandex" {
  cloud_id                 = var.cloud_id
  folder_id                = var.folder_id
  zone                     = var.default_zone
  service_account_key_file = file("~/.authorized_key.json")
}
```

### `variables.tf`

```hcl
variable "cloud_id" {
  type        = string
  description = "Yandex Cloud ID"
}

variable "folder_id" {
  type        = string
  description = "Yandex Cloud folder ID"
}

variable "default_zone" {
  type        = string
  default     = "ru-central1-a"
  description = "Зона доступности по умолчанию"
}

variable "ssh_user" {
  type        = string
  default     = "ubuntu"
  description = "Пользователь для подключения по SSH"
}

variable "ssh_public_key_path" {
  type        = string
  default     = "~/.ssh/id_ed25519.pub"
  description = "Путь к публичному SSH-ключу"
}
```

### `vpc.tf`

```hcl
# Создание облачной сети (VPC)
resource "yandex_vpc_network" "main" {
  name = "main-vpc"
}

# Публичная подсеть
resource "yandex_vpc_subnet" "public" {
  name           = "public"
  zone           = var.default_zone
  network_id     = yandex_vpc_network.main.id
  v4_cidr_blocks = ["192.168.10.0/24"]
}

# Приватная подсеть (маршрутизация привязывается через route_table_id)
resource "yandex_vpc_subnet" "private" {
  name           = "private"
  zone           = var.default_zone
  network_id     = yandex_vpc_network.main.id
  v4_cidr_blocks = ["192.168.20.0/24"]
  route_table_id = yandex_vpc_route_table.nat_instance_route.id
}

# Группа безопасности для NAT-инстанса
resource "yandex_vpc_security_group" "nat_instance_sg" {
  name       = "nat-instance-sg"
  network_id = yandex_vpc_network.main.id

  egress {
    protocol       = "ANY"
    description    = "any"
    v4_cidr_blocks = ["0.0.0.0/0"]
    from_port      = 0
    to_port        = 65535
  }

  ingress {
    protocol       = "TCP"
    description    = "ssh"
    v4_cidr_blocks = ["0.0.0.0/0"]
    port           = 22
  }

  ingress {
    protocol       = "TCP"
    description    = "ext-http"
    v4_cidr_blocks = ["0.0.0.0/0"]
    port           = 80
  }

  ingress {
    protocol       = "TCP"
    description    = "ext-https"
    v4_cidr_blocks = ["0.0.0.0/0"]
    port           = 443
  }
}
```

### `nat_instance.tf`

```hcl
resource "yandex_compute_instance" "nat_instance" {
  name        = "nat-instance"
  hostname    = "nat-instance"
  platform_id = "standard-v3"
  zone        = var.default_zone

  resources {
    cores  = 2
    memory = 2
  }

  boot_disk {
    initialize_params {
      image_id = "fd80mrhj8fl2oe87o4e1"
      size     = 20
    }
  }

  network_interface {
    subnet_id          = yandex_vpc_subnet.public.id
    nat                = true
    ip_address         = "192.168.10.254"
    security_group_ids = [yandex_vpc_security_group.nat_instance_sg.id]
  }

  metadata = {
    ssh-keys = "${var.ssh_user}:${file(var.ssh_public_key_path)}"
  }
}
```

### `route_table.tf`

```hcl
resource "yandex_vpc_route_table" "nat_instance_route" {
  name       = "nat-instance-route"
  network_id = yandex_vpc_network.main.id

  static_route {
    destination_prefix = "0.0.0.0/0"
    next_hop_address   = "192.168.10.254"
  }
}
```

### `vms.tf`

```hcl
# Виртуальная машина в публичной подсети (с публичным IP)
resource "yandex_compute_instance" "public_vm" {
  name        = "public-vm"
  hostname    = "public-vm"
  platform_id = "standard-v3"
  zone        = var.default_zone

  resources {
    cores  = 2
    memory = 2
  }

  boot_disk {
    initialize_params {
      image_id = "fd80mrhj8fl2oe87o4e1"
      size     = 20
    }
  }

  network_interface {
    subnet_id = yandex_vpc_subnet.public.id
    nat       = true
  }

  metadata = {
    ssh-keys = "${var.ssh_user}:${file(var.ssh_public_key_path)}"
  }
}

# Виртуальная машина в приватной подсети (только внутренний IP)
resource "yandex_compute_instance" "private_vm" {
  name        = "private-vm"
  hostname    = "private-vm"
  platform_id = "standard-v3"
  zone        = var.default_zone

  resources {
    cores  = 2
    memory = 2
  }

  boot_disk {
    initialize_params {
      image_id = "fd80mrhj8fl2oe87o4e1"
      size     = 20
    }
  }

  network_interface {
    subnet_id = yandex_vpc_subnet.private.id
    nat       = false
  }

  metadata = {
    ssh-keys = "${var.ssh_user}:${file(var.ssh_public_key_path)}"
  }
}
```

### `outputs.tf`

```hcl
output "public_vm_external_ip" {
  description = "Внешний IP-адрес публичной ВМ"
  value       = yandex_compute_instance.public_vm.network_interface[0].nat_ip_address
}

output "private_vm_internal_ip" {
  description = "Внутренний IP-адрес приватной ВМ"
  value       = yandex_compute_instance.private_vm.network_interface[0].ip_address
}

output "nat_instance_external_ip" {
  description = "Внешний IP-адрес NAT-инстанса"
  value       = yandex_compute_instance.nat_instance.network_interface[0].nat_ip_address
}
```

### `terraform.tfvars`

```hcl
cloud_id  = "b1gxxxxxxxxxxxxxxxx"
folder_id = "b1gxxxxxxxxxxxxxxxx"
```

---

## 🚀 Развёртывание

### 1. Требования

- Установленный [Terraform](https://developer.hashicorp.com/terraform/downloads) ≥ 1.3
- Настроенный [Yandex CLI](https://cloud.yandex.ru/docs/cli/quickstart) и сервисный аккаунт с ключом `~/.authorized_key.json`
- SSH-ключ (`~/.ssh/id_ed25519.pub` по умолчанию)

### 2. Клонирование и инициализация

```bash
git clone https://github.com/axeles-84/15.1.git
cd 15.1
terraform init -upgrade
```

### 3. Применение конфигурации

```bash
terraform plan
terraform apply
```

После успешного применения Terraform выведет IP-адреса:

```text
public_vm_external_ip    = "xxx.xxx.xxx.xxx"
private_vm_internal_ip   = "192.168.20.x"
nat_instance_external_ip = "xxx.xxx.xxx.xxx"
```

---

## ✅ Проверка

### Доступ в интернет с публичной ВМ

```bash
ssh ubuntu@<public_vm_external_ip>
ping -c 4 ya.ru
```

### Доступ в интернет с приватной ВМ (через Jump-хост)

```bash
ssh -J ubuntu@<public_vm_external_ip> ubuntu@<private_vm_internal_ip>
ping -c 4 ya.ru
```

Трафик `private-vm` проходит через NAT-инстанс `192.168.10.254`, поэтому ping должен быть успешным.

---

## 🧹 Удаление инфраструктуры

```bash
terraform destroy
```

---

## ⚠️ Примечания

- Файлы `terraform.tfstate` и `terraform.tfstate.backup` содержат состояние инфраструктуры. В реальном проекте их не следует коммитить — добавьте их в `.gitignore`, а состояние храните в удалённом backend (например, в Yandex Object Storage).
- `terraform.tfvars` в этом репозитории содержит реальные `cloud_id` и `folder_id`. Для публичного проекта значения лучше передавать через переменные окружения или отдельный файл, не попадающий в Git.
