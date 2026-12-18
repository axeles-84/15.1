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
  default     = "ru-central1-e"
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