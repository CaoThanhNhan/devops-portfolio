variable "region" {
  description = "AWS region. ap-southeast-1 (Singapore) is the closest general region to Vietnam."
  type        = string
  default     = "ap-southeast-1"
}

variable "project" {
  type    = string
  default = "deploylog"
}

variable "environment" {
  type    = string
  default = "dev"

  validation {
    condition     = contains(["dev", "staging", "production"], var.environment)
    error_message = "environment must be dev, staging or production."
  }
}

variable "vpc_cidr" {
  type    = string
  default = "10.20.0.0/16"
}

variable "admin_cidr" {
  description = "CIDR allowed to reach the app server over SSH, for example 203.0.113.7/32. No default on purpose."
  type        = string

  validation {
    condition     = var.admin_cidr != "0.0.0.0/0"
    error_message = "Do not open SSH to the whole internet. Use your own IP with /32."
  }
}

variable "ssh_public_key" {
  description = "Public key installed on the app server."
  type        = string
}

variable "instance_type" {
  type    = string
  default = "t3.micro"
}

variable "db_instance_class" {
  type    = string
  default = "db.t4g.micro"
}

variable "db_username" {
  type    = string
  default = "deploylog"
}
