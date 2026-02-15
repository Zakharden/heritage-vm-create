# heritage-vm-create

Terraform для создания EC2 VM в AWS, чтобы новые VM были максимально похожи на те, что вы создавали вручную.

Обучающий файл: `LEARNING_GUIDE_RU.md`.

## 1) Установка и запуск Terraform

1. Установите Terraform (рекомендую 1.6+).

Быстрая установка:

- macOS (Homebrew):

```bash
brew tap hashicorp/tap
brew install hashicorp/tap/terraform
```

- Ubuntu/Debian (APT):

```bash
sudo apt-get update && sudo apt-get install -y gnupg software-properties-common curl
curl -fsSL https://apt.releases.hashicorp.com/gpg | sudo gpg --dearmor -o /usr/share/keyrings/hashicorp-archive-keyring.gpg
echo "deb [signed-by=/usr/share/keyrings/hashicorp-archive-keyring.gpg] https://apt.releases.hashicorp.com $(lsb_release -cs) main" | sudo tee /etc/apt/sources.list.d/hashicorp.list
sudo apt-get update && sudo apt-get install -y terraform
```

- Amazon Linux / RHEL-like (YUM/DNF):

```bash
sudo yum install -y yum-utils || true
sudo dnf install -y dnf-plugins-core || true
sudo yum-config-manager --add-repo https://rpm.releases.hashicorp.com/AmazonLinux/hashicorp.repo || true
sudo dnf config-manager --add-repo https://rpm.releases.hashicorp.com/AmazonLinux/hashicorp.repo || true
sudo yum -y install terraform || sudo dnf -y install terraform
```

Проверка:

```bash
terraform version
```
2. В каталоге `heritage-vm-create` создайте свои переменные:

```bash
cp terraform.tfvars.example terraform.tfvars
```

3. Запуск:

```bash
terraform init
terraform plan
terraform apply
```

Удаление:

```bash
terraform destroy
```

Важно:
- `terraform.tfvars` не коммитится (в `.gitignore`), потому что там обычно появляются чувствительные/локальные параметры.

Полезные опции:
- Фиксированный публичный IP (Elastic IP) для конкретной ноды: в `nodes` укажите `attach_eip = true`.
- Создать отдельную Security Group под кластер: `create_security_group = true` + `security_group_ingress_rules = [...]`.
- Шаблоны параметров (flavors): `flavors.worker`, `flavors.master` и т.д., а в `nodes` выбираете `flavor`.

## Скрипты (best practice)

В каталоге `scripts/` есть готовые обертки:

```bash
./scripts/check.sh    # fmt + validate (без AWS)
./scripts/plan.sh     # check + план (нужны AWS креды)
./scripts/apply.sh    # применить plan (интерактивно)
./scripts/apply.sh --auto-approve
./scripts/destroy.sh
./scripts/destroy.sh --auto-approve
```

Снять параметры со старой VM и сгенерировать `terraform.tfvars`:

```bash
./scripts/from-instance.sh i-xxxxxxxxxxxxxxxxx --region us-east-1 --out terraform.tfvars
```

Если `terraform validate/plan` зависает или падает с `timeout while waiting for plugin to start`, часто помогает отключить IMDS:

```bash
export AWS_EC2_METADATA_DISABLED=true
```

Скрипты из `scripts/` выставляют `TF_PLUGIN_TIMEOUT=10m` и отключают IMDS для `terraform validate`.

## Remote state (опционально, best practice)

По умолчанию Terraform пишет state локально. Для команды и CI обычно лучше S3 backend + DynamoDB lock.

1. Скопируйте `backend.tf.example` в `backend.tf` и заполните параметры (bucket/key/region/dynamodb_table).
2. Выполните `terraform init` (он предложит мигрировать state).

## 2) AWS “токен”: что нажимать в AWS (Access Key) и как подключить Terraform

Ниже самый простой путь через IAM Access Key (Access key ID + Secret access key).

### Шаги в AWS Console (IAM)

1. Откройте AWS Console.
2. Перейдите в **IAM** -> **Users** -> **Create user**.
3. Задайте имя, например `terraform`.
4. На шаге Permissions:
   - для старта можно выбрать **Attach policies directly** и дать:
     - `AmazonEC2FullAccess`
     - `AmazonVPCReadOnlyAccess`
   - если будете указывать `iam_instance_profile` (роль на VM), дополнительно нужны права `iam:PassRole` на эту роль.
5. Создайте пользователя.
6. Откройте пользователя -> вкладка **Security credentials** -> **Access keys** -> **Create access key**.
7. Тип выберите **Command Line Interface (CLI)**, создайте ключ и сохраните:
   - **Access key ID**
   - **Secret access key** (показывается один раз)

### Если `bash: aws: command not found` (установка AWS CLI)

AWS CLI не обязателен для Terraform, но удобен, чтобы быстро вытаскивать параметры старых VM.

Linux (официальная установка AWS CLI v2):

```bash
sudo dnf -y install unzip || sudo yum -y install unzip || sudo apt-get update && sudo apt-get install -y unzip
curl -sSLo awscliv2.zip https://awscli.amazonaws.com/awscli-exe-linux-x86_64.zip
unzip -q awscliv2.zip
sudo ./aws/install --update
aws --version
```

### Подключение на машине, где запускаете Terraform

Вариант A (через AWS CLI profile):

```bash
aws configure --profile heritage
export AWS_PROFILE=heritage
export AWS_REGION=us-east-1
```

Вариант B (через env vars напрямую):

```bash
export AWS_ACCESS_KEY_ID="..."
export AWS_SECRET_ACCESS_KEY="..."
export AWS_REGION="us-east-1"
```

После этого `terraform init/plan/apply` будет работать.

Примечание:
- Если Terraform запускается на EC2 с прикрепленной IAM ролью, Access Key обычно не нужен. Тогда роль прикрепляется в AWS Console: **EC2 -> Instances -> выбрать инстанс -> Actions -> Security -> Modify IAM role**.

## 3) Что нужно от старых VM, чтобы новая была “как старая”

Чтобы 1-в-1 повторить параметры, скиньте по 1 старой VM (лучше 1 master и 1 worker, если они отличаются):

- AWS Region (например, `us-east-1`).
- AMI ID (`ami-...`) и ОС (Ubuntu/RHEL и т.д.).
  - если AMI не из вашего аккаунта, возможно понадобится указать `ami_owners` (owner ID или `aws-marketplace`/`amazon`)
- Instance type (например, `t3.large`).
- Subnet ID (`subnet-...`) и VPC ID (`vpc-...`).
- Security Groups (список `sg-...`).
- Key pair name (если есть SSH key pair).
- IAM role / Instance profile (если прикрепляли).
- Storage:
  - root disk: размер/тип (`gp3`/`gp2`/`io2`), шифрование, delete-on-termination
  - дополнительные EBS диски (device_name + size/type)
- Public IP:
  - назначается ли auto public IP в subnet
  - есть ли Elastic IP (EIP)
- Tags (какие стоят на VM).
- Опции безопасности:
  - IMDSv2 (Instance metadata options: tokens required/optional)
  - Termination protection

### Самый быстрый способ прислать параметры (через AWS CLI)

Если у вас есть AWS CLI, выполните (подставьте ваш `i-...`) и пришлите JSON:

```bash
aws ec2 describe-instances \
  --instance-ids i-xxxxxxxxxxxxxxxxx \
  --query 'Reservations[0].Instances[0].{ImageId:ImageId,InstanceType:InstanceType,SubnetId:SubnetId,VpcId:VpcId,KeyName:KeyName,SecurityGroups:SecurityGroups[].GroupId,IamInstanceProfile:IamInstanceProfile.Arn,MetadataOptions:MetadataOptions,DisableApiTermination:DisableApiTermination,Monitoring:Monitoring.State,BlockDeviceMappings:BlockDeviceMappings,Tags:Tags}' \
  --output json
```

После этого я подставлю значения в `terraform.tfvars.example` и/или добавлю дополнительные параметры в Terraform, если выяснится, что чего-то не хватает.
