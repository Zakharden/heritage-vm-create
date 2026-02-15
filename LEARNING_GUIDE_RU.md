# Учебник: Terraform для EC2 в `heritage-vm-create`

Этот файл объясняет:
- как устроен репозиторий;
- где и как описываются VM (EC2) в Terraform;
- как работают `flavors` и `nodes`;
- что считается “network” в этом проекте;
- какие протоколы и AWS API вызываются при создании ресурсов;
- как запускать `plan/apply/destroy` безопасно и повторяемо.

## 1) Как Terraform “видит” проект

Terraform читает **все** файлы `*.tf` в текущей директории и объединяет их в один модуль.

Имя файла не важно: `main.tf` это просто распространенная традиция. В этом проекте конфигурация разнесена по файлам “по смыслу”.

## 2) Структура репозитория (что где лежит)

Основные `.tf`:
- `versions.tf`: версии Terraform и провайдера AWS.
- `providers.tf`: настройки провайдера AWS (регион берется из `var.aws_region`).
- `variables.tf`: входные параметры (что вы меняете в `terraform.tfvars`).
- `locals.tf`: вычисляемые значения (например, “развернутые” настройки нод из flavors).
- `data.tf`: data-sources (чтение существующих объектов AWS: AMI, subnet).
- `security_group.tf`: опционально создаваемая Security Group и ее rules.
- `instance.tf`: EC2 instances (ноды кластера).
- `eip.tf`: Elastic IP для отдельных нод (если включено в `nodes`).
- `outputs.tf`: вывод полезных данных после `apply` (instance id, IP и т.д.).
- `main.tf`: комментарий-подсказка, что проект разнесен по файлам.

Файлы/папки для запуска:
- `terraform.tfvars.example`: пример конфигурации. Обычно вы копируете его в `terraform.tfvars` и заполняете своими значениями.
- `scripts/`: оболочки “best practice” для запуска.
- `Makefile`: альтернативный запуск через `make plan`, `make apply` и т.д.
- `backend.tf.example`: пример remote state (S3 + DynamoDB lock), если захотите.

## 3) Главная идея: flavors + nodes

### Flavors

`flavors` это “шаблоны” параметров VM:
- `instance_type` (тип инстанса: CPU/RAM);
- `root_volume_size_gb` (размер root диска).

Пример:
```hcl
flavors = {
  worker = { instance_type = "t2.medium", root_volume_size_gb = 40 }
  master = { instance_type = "t2.medium", root_volume_size_gb = 60 }
}
```

### Nodes

`nodes` это конкретные VM, которые будут созданы.
Ключ map это **имя ноды**, оно пойдет в tag `Name`.

Минимально нужно указать:
- `role` (для читаемости и тегов);
- `flavor` (какой шаблон применить).

Опционально:
- `attach_eip = true` чтобы закрепить за этой нодой Elastic IP;
- `associate_public_ip_address` чтобы переопределить дефолт;
- `private_ip` если нужно фиксировать private IP (обычно не нужно);
- `instance_type` и `root_volume_size_gb` чтобы переопределить flavor точечно;
- `tags` (пер-нодовые теги).

Пример:
```hcl
nodes = {
  "vm-k8s-w3" = { role = "worker", flavor = "worker" }
  "vm-k8s-w4" = { role = "worker", flavor = "worker" }
  "vm-k8s-m2" = { role = "master", flavor = "master", attach_eip = true }
}
```

Что получится:
- будут созданы 3 EC2 instances с root диском 40/40/60, потому что так описаны flavors;
- у `vm-k8s-m2` будет создан и привязан Elastic IP;
- у всех ресурсов будут теги из `tags` + автоматически добавятся `Name/Role/Flavor` на инстансы и их EBS volumes.

## 4) Что в проекте считается “network”

В терминах этого проекта “network” это:
- `subnet_id`: где создается VM;
- `associate_public_ip_address`: назначать ли public IP при запуске (если subnet public);
- Security Groups (одна общая SG на кластер или существующие SG).

### Security Group: варианты

Вариант A (часто удобнее): создаем отдельную SG для кластера:
- `create_security_group = true`
- задаем `security_group_ingress_rules` и (при желании) `security_group_egress_rules`.

Вариант B: используем существующие SG:
- `create_security_group = false`
- `vpc_security_group_ids = ["sg-..."]`

Рекомендация:
- не открывайте “All traffic 0.0.0.0/0”;
- для кластера обычно нужен свободный трафик **между нодами**, это лучше делать правилом `self = true` внутри SG;
- SSH лучше ограничить вашим IP `/32` или вообще использовать bastion/SSM.

## 5) Как запускается (правильный порядок)

1. Настройте креды AWS (Access Key или IAM role на машине).
2. Создайте/обновите `terraform.tfvars`.
3. Проверка конфигурации:
```bash
./scripts/check.sh
```
4. План:
```bash
./scripts/plan.sh
```
5. Применение:
```bash
./scripts/apply.sh
```
6. Удаление:
```bash
./scripts/destroy.sh
```

## 6) Какие протоколы используются

Terraform (AWS provider) общается с AWS по:
- `HTTPS` (TLS) на `443` до AWS API endpoints (например, EC2 endpoint в вашем регионе).
- Авторизация запросов: AWS Signature v4 (подпись запросов ключами/токеном).

Дополнительно (если используется IAM role на EC2):
- `HTTP` до `169.254.169.254` (EC2 Instance Metadata Service, IMDS) чтобы получить временные креды.
- IMDSv2 использует запрос за токеном, потом запросы с этим токеном.

То, что вы обычно используете для доступа к VM:
- `SSH` это TCP `22` (если вы открыли порт в SG и есть key pair).

## 7) Какие AWS API “дергаются” при создании ресурсов

Важно: точный набор вызовов может отличаться в зависимости от версии провайдера и вашего конфига, но “в среднем” выглядит так.

Data sources:
- `data.aws_subnet.selected`: `DescribeSubnets`.
- `data.aws_ami.selected`: `DescribeImages`.

Security Group:
- `aws_security_group.cluster`: `CreateSecurityGroup`, `CreateTags`, `DescribeSecurityGroups`.
- `aws_security_group_rule.cluster_ingress`: `AuthorizeSecurityGroupIngress`.
- `aws_security_group_rule.cluster_egress`: `AuthorizeSecurityGroupEgress`.

Instances:
- `aws_instance.node`: `RunInstances`, `CreateTags`, затем серия `DescribeInstances` (провайдер ждет, пока инстанс станет `running`).

Elastic IP:
- `aws_eip.node`: `AllocateAddress`, `CreateTags`.
- `aws_eip_association.node`: `AssociateAddress`.

При `destroy` будут обратные операции:
- `DisassociateAddress`, `ReleaseAddress`;
- `TerminateInstances`;
- `RevokeSecurityGroupIngress/Egress`, `DeleteSecurityGroup`.

## 8) Частые ошибки и как чинить

### `InvalidAMIID.Malformed` или AMI “не находится”

Причина:
- вы указали не `ami-...` или AMI недоступен в этом регионе/аккаунте.

Что делать:
- берите `ami_id` из старой VM;
- проверьте регион `aws_region`;
- если AMI чужой/маркетплейс, настройте `ami_owners`.

### `timeout while waiting for plugin to start`

Обычно это связано с тем, что AWS provider долго ищет креды (включая IMDS).

Что делать:
- попробуйте `export AWS_EC2_METADATA_DISABLED=true`;
- скрипты уже ставят `TF_PLUGIN_TIMEOUT=10m` и отключают IMDS для `terraform validate`.

### “Случайно открыл все порты наружу”

Правило “all traffic from 0.0.0.0/0” это почти всегда плохая идея.

Лучше:
- `self = true` для intra-cluster;
- SSH только с вашего IP `/32` или через bastion/SSM.

## 9) Как добавить еще одного worker

1. Добавьте ноду в `nodes`:
```hcl
nodes = {
  "vm-k8s-w3" = { role = "worker", flavor = "worker" }
  "vm-k8s-w4" = { role = "worker", flavor = "worker" }
  "vm-k8s-w5" = { role = "worker", flavor = "worker" }
  "vm-k8s-m2" = { role = "master", flavor = "master", attach_eip = true }
}
```
2. `./scripts/plan.sh`, затем `./scripts/apply.sh`.

