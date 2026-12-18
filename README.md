# ☁️ Terraform: Yandex Cloud — NAT-инстанс и приватная подсеть

Учебный проект: изолированная VPC с публичной и приватной подсетями, NAT-инстансом для выхода в интернет и двумя ВМ для проверки.

## 🏗️ Архитектура

```text
VPC
├── public  192.168.10.0/24 ── NAT (192.168.10.254) + public-vm (внешний IP)
└── private 192.168.20.0/24 ── private-vm (внутренний IP) → route 0.0.0.0/0 → NAT
```

## 📂 Файлы

| Файл | Назначение |
|---|---|
| `providers.tf` | Провайдер `yandex-cloud/yandex` |
| `variables.tf` | Переменные (`cloud_id`, `folder_id`, SSH) |
| `vpc.tf` | Сеть, подсети `public`/`private`, security group |
| `nat_instance.tf` | NAT-инстанс `192.168.10.254` |
| `route_table.tf` | Маршрут `0.0.0.0/0 → 192.168.10.254` |
| `vms.tf` | `public-vm` и `private-vm` |
| `outputs.tf` | IP-адреса после apply |
| `terraform.tfvars` | Значения `cloud_id`, `folder_id` |

## 🚀 Запуск

```bash
terraform init -upgrade
terraform apply
```

## ✅ Проверка

**Публичная ВМ:**
```bash
ssh ubuntu@<public_vm_external_ip>
ping -c 4 ya.ru
```
![Публичная ВМ — доступ в интернет](1.PNG)

**Приватная ВМ (через Jump-хост):**
```bash
ssh -J ubuntu@<public_vm_external_ip> ubuntu@<private_vm_internal_ip>
ping -c 4 ya.ru
```
![Приватная ВМ — доступ в интернет через NAT](2.PNG)

**Таблица маршрутов:**
![Route table](3.PNG)

## 🧹 Удаление

```bash
terraform destroy
```
