variable "aws_region" {
  description = "AWS region (например: us-east-1)."
  type        = string

  validation {
    condition     = can(regex("^[a-z]{2}(-[a-z]+)+-\\d+$", var.aws_region))
    error_message = "aws_region должен выглядеть как us-east-1."
  }
}

variable "ami_id" {
  description = "AMI ID (ami-...). Обязателен, если создаете nodes."
  type        = string
  default     = null

  validation {
    condition     = length(var.nodes) == 0 || can(regex("^ami-[0-9a-fA-F]+$", var.ami_id))
    error_message = "ami_id должен быть реальным AMI ID вида ami-0123456789abcdef0."
  }
}

variable "ami_owners" {
  description = "Owners для поиска AMI (self/amazon/aws-marketplace или AWS Account ID)."
  type        = list(string)
  default     = ["self", "amazon", "aws-marketplace"]

  validation {
    condition     = length(var.ami_owners) > 0
    error_message = "ami_owners не должен быть пустым."
  }
}

variable "subnet_id" {
  description = "Subnet ID (subnet-...). Обязателен, если создаете nodes или create_security_group=true."
  type        = string
  default     = null

  validation {
    condition     = !(length(var.nodes) > 0 || var.create_security_group) || can(regex("^subnet-[0-9a-fA-F]+$", var.subnet_id))
    error_message = "subnet_id должен быть вида subnet-0123abcd..."
  }
}

variable "associate_public_ip_address" {
  description = "Дефолт для nodes[*].associate_public_ip_address."
  type        = bool
  default     = true
}

variable "key_name" {
  description = "EC2 Key Pair name (если нужен SSH доступ)."
  type        = string
  default     = null
}

variable "iam_instance_profile" {
  description = "Имя IAM Instance Profile (роль на VM)."
  type        = string
  default     = null
}

variable "monitoring" {
  description = "Detailed monitoring (CloudWatch)."
  type        = bool
  default     = false
}

variable "ebs_optimized" {
  description = "EBS-optimized instance."
  type        = bool
  default     = false
}

variable "disable_api_termination" {
  description = "Termination protection."
  type        = bool
  default     = false
}

variable "user_data" {
  description = "User data (cloud-init / bash). Обычно удобно: file(\"cloud-init.yaml\") или file(\"bootstrap.sh\")."
  type        = string
  default     = null
}

variable "imds_http_tokens" {
  description = "IMDSv2: required или optional."
  type        = string
  default     = "required"

  validation {
    condition     = contains(["required", "optional"], var.imds_http_tokens)
    error_message = "imds_http_tokens должен быть \"required\" или \"optional\"."
  }
}

variable "root_volume_type" {
  description = "Тип root EBS (например: gp3)."
  type        = string
  default     = "gp3"
}

variable "root_iops" {
  description = "IOPS для root EBS (актуально для gp3/io1/io2). null = default."
  type        = number
  default     = null
}

variable "root_throughput" {
  description = "Throughput для root EBS (MiB/s, актуально для gp3). null = default."
  type        = number
  default     = null
}

variable "root_encrypted" {
  description = "Шифровать root EBS."
  type        = bool
  default     = true
}

variable "root_kms_key_id" {
  description = "KMS key id/arn для root EBS. null = AWS-managed key (если включено шифрование)."
  type        = string
  default     = null
}

variable "root_delete_on_termination" {
  description = "Удалять root EBS при удалении инстанса."
  type        = bool
  default     = true
}

variable "ebs_block_devices" {
  description = "Дополнительные EBS диски (одинаковые для всех nodes)."
  type = list(object({
    device_name           = string
    volume_size_gb        = number
    volume_type           = optional(string, "gp3")
    iops                  = optional(number)
    throughput            = optional(number)
    encrypted             = optional(bool, true)
    kms_key_id            = optional(string)
    delete_on_termination = optional(bool, true)
  }))
  default = []
}

variable "tags" {
  description = "Теги, которые будут добавлены на все ресурсы."
  type        = map(string)
  default     = {}
}

variable "flavors" {
  description = "Шаблоны (flavors) для nodes."
  type = map(object({
    instance_type       = string
    root_volume_size_gb = number
  }))

  default = {
    worker = {
      instance_type       = "t2.medium"
      root_volume_size_gb = 40
    }
    master = {
      instance_type       = "t2.medium"
      root_volume_size_gb = 60
    }
  }

  validation {
    condition = alltrue([
      for _, f in var.flavors :
      f.root_volume_size_gb >= 8 && f.root_volume_size_gb <= 16384
    ])
    error_message = "flavors[*].root_volume_size_gb должен быть в диапазоне 8..16384."
  }
}

variable "nodes" {
  description = "Ноды кластера (ключ = имя ноды, которое пойдет в tag Name)."
  type = map(object({
    role                        = string
    flavor                      = string
    attach_eip                  = optional(bool, false)
    associate_public_ip_address = optional(bool)
    private_ip                  = optional(string)

    # Overrides (если нужно отличаться от flavor).
    instance_type       = optional(string)
    root_volume_size_gb = optional(number)

    tags = optional(map(string), {})
  }))
  default = {}

  validation {
    condition     = alltrue([for _, n in var.nodes : contains(keys(var.flavors), n.flavor)])
    error_message = "nodes[*].flavor должен существовать в flavors."
  }

  validation {
    condition = alltrue([
      for _, n in var.nodes :
      try(n.private_ip, null) == null || can(regex("^\\d{1,3}(?:\\.\\d{1,3}){3}$", n.private_ip))
    ])
    error_message = "nodes[*].private_ip должен быть IPv4 адресом (например: 10.0.1.10)."
  }

  validation {
    condition = alltrue([
      for _, n in var.nodes :
      try(n.root_volume_size_gb, null) == null || (n.root_volume_size_gb >= 8 && n.root_volume_size_gb <= 16384)
    ])
    error_message = "nodes[*].root_volume_size_gb должен быть в диапазоне 8..16384."
  }
}

variable "create_security_group" {
  description = "Создать отдельную Security Group под nodes (в VPC, где находится subnet_id)."
  type        = bool
  default     = false
}

variable "vpc_security_group_ids" {
  description = "Дополнительные существующие Security Group IDs (sg-...), которые будут добавлены к созданной SG."
  type        = list(string)
  default     = []

  validation {
    condition     = length(var.nodes) == 0 || var.create_security_group || length(var.vpc_security_group_ids) > 0
    error_message = "Если create_security_group=false и nodes не пустой, нужно указать хотя бы одну SG в vpc_security_group_ids."
  }

  validation {
    condition = alltrue([
      for id in var.vpc_security_group_ids : can(regex("^sg-[0-9a-fA-F]+$", id))
    ])
    error_message = "Каждый элемент vpc_security_group_ids должен быть вида sg-0123abcd..."
  }
}

variable "security_group_name" {
  description = "Имя Security Group (если create_security_group=true). null = используем security_group_name_prefix + рандомный суффикс."
  type        = string
  default     = null
}

variable "security_group_name_prefix" {
  description = "name_prefix для Security Group (если security_group_name=null). Обычно удобно: vm-k8s-"
  type        = string
  default     = "heritage-"
}

variable "security_group_description" {
  description = "Описание Security Group (если create_security_group=true)."
  type        = string
  default     = "Managed by Terraform"
}

variable "security_group_ingress_rules" {
  description = "Ingress rules для создаваемой Security Group (если create_security_group=true)."
  type = list(object({
    description              = optional(string)
    protocol                 = string
    from_port                = number
    to_port                  = number
    cidr_blocks              = optional(list(string), [])
    self                     = optional(bool, false)
    source_security_group_id = optional(string)
  }))
  default = []

  validation {
    condition = alltrue([
      for r in var.security_group_ingress_rules :
      r.description == null || can(regex("^[0-9A-Za-z_ .:/()#,@\\[\\]+=&;{}!$*-]*$", r.description))
    ])
    error_message = "security_group_ingress_rules.description должен содержать только ASCII символы, разрешенные AWS для SG rule description."
  }

  validation {
    condition = alltrue([
      for r in var.security_group_ingress_rules :
      r.from_port >= 0 && r.from_port <= 65535 && r.to_port >= 0 && r.to_port <= 65535 && r.from_port <= r.to_port
    ])
    error_message = "security_group_ingress_rules: порты должны быть в диапазоне 0..65535 и from_port <= to_port."
  }

  validation {
    condition = alltrue([
      for r in var.security_group_ingress_rules :
      length(r.cidr_blocks) > 0 || r.self || try(r.source_security_group_id, null) != null
    ])
    error_message = "security_group_ingress_rules: задайте хотя бы одно из: cidr_blocks, self=true или source_security_group_id."
  }

  validation {
    condition = alltrue([
      for r in var.security_group_ingress_rules :
      try(r.source_security_group_id, null) == null || can(regex("^sg-[0-9a-fA-F]+$", r.source_security_group_id))
    ])
    error_message = "security_group_ingress_rules.source_security_group_id должен быть вида sg-0123abcd..."
  }
}

variable "security_group_egress_rules" {
  description = "Egress rules для создаваемой Security Group (если create_security_group=true). По умолчанию: весь исходящий трафик разрешен."
  type = list(object({
    description              = optional(string)
    protocol                 = string
    from_port                = number
    to_port                  = number
    cidr_blocks              = optional(list(string), [])
    self                     = optional(bool, false)
    source_security_group_id = optional(string)
  }))

  default = [
    {
      description = "All egress"
      protocol    = "-1"
      from_port   = 0
      to_port     = 0
      cidr_blocks = ["0.0.0.0/0"]
    }
  ]

  validation {
    condition = alltrue([
      for r in var.security_group_egress_rules :
      r.description == null || can(regex("^[0-9A-Za-z_ .:/()#,@\\[\\]+=&;{}!$*-]*$", r.description))
    ])
    error_message = "security_group_egress_rules.description должен содержать только ASCII символы, разрешенные AWS для SG rule description."
  }

  validation {
    condition = alltrue([
      for r in var.security_group_egress_rules :
      r.from_port >= 0 && r.from_port <= 65535 && r.to_port >= 0 && r.to_port <= 65535 && r.from_port <= r.to_port
    ])
    error_message = "security_group_egress_rules: порты должны быть в диапазоне 0..65535 и from_port <= to_port."
  }

  validation {
    condition = alltrue([
      for r in var.security_group_egress_rules :
      length(r.cidr_blocks) > 0 || r.self || try(r.source_security_group_id, null) != null
    ])
    error_message = "security_group_egress_rules: задайте хотя бы одно из: cidr_blocks, self=true или source_security_group_id."
  }

  validation {
    condition = alltrue([
      for r in var.security_group_egress_rules :
      try(r.source_security_group_id, null) == null || can(regex("^sg-[0-9a-fA-F]+$", r.source_security_group_id))
    ])
    error_message = "security_group_egress_rules.source_security_group_id должен быть вида sg-0123abcd..."
  }
}

