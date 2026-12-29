# Домашнее задание к занятию «Очереди RabbitMQ» — Власов Николай

## Описание стенда

Виртуализация: Oracle VM VirtualBox.

Операционная система: Ubuntu 24.04.5 LTS.

| Сервер | IP-адрес | RabbitMQ | Erlang |
|---|---|---|---|
| rmq01 | 192.168.56.10 | 3.12.1 | 25.3.2.8 |
| Sparta | 192.168.56.11 | 3.12.1 | 25.3.2.8 |

Для связи между виртуальными машинами используется сеть Host-only. Для доступа в интернет используется NAT.

---

## Задание 1. Установка RabbitMQ

Установлен RabbitMQ:

```bash
sudo apt install -y rabbitmq-server
```

Проверено состояние службы:

```bash
sudo systemctl is-active rabbitmq-server
```

Подключён Management Plugin:

```bash
sudo rabbitmq-plugins enable rabbitmq_management
```

Создан пользователь rmqadmin с правами администратора.

Веб-интерфейс доступен по адресу:

http://192.168.56.10:15672

![RabbitMQ Management](task1-rabbitmq.png)

---

## Задание 2. Отправка и получение сообщений

Использованы Python 3.12.3 и библиотека Pika 1.5.2.

Создано виртуальное окружение Python:

```bash
python3 -m venv ~/rabbitmq-venv
source ~/rabbitmq-venv/bin/activate
pip install pika
```

Скрипты подготовлены самостоятельно на основе стандартного примера RabbitMQ. Пароль запрашивается при запуске и не хранится в исходном коде.

### producer.py

```python
import pika
from getpass import getpass

credentials = pika.PlainCredentials(
    'rmqadmin', getpass('Password: ')
)

connection = pika.BlockingConnection(
    pika.ConnectionParameters(
        host='192.168.56.10',
        credentials=credentials
    )
)

channel = connection.channel()
channel.queue_declare(queue='hello')

channel.basic_publish(
    exchange='',
    routing_key='hello',
    body='Hello World!'
)

print(" [x] Sent 'Hello World!'")
connection.close()
```

После запуска producer.py создана очередь hello, содержащая одно сообщение.

![Очередь hello](task2-queue.png)

### consumer.py

```python
import pika
from getpass import getpass

credentials = pika.PlainCredentials(
    'rmqadmin', getpass('Password: ')
)

connection = pika.BlockingConnection(
    pika.ConnectionParameters(
        host='192.168.56.10',
        credentials=credentials
    )
)

channel = connection.channel()
channel.queue_declare(queue='hello')

def callback(ch, method, properties, body):
    print(f" [x] Received {body.decode()}")

channel.basic_consume(
    queue='hello',
    auto_ack=True,
    on_message_callback=callback
)

print(' [*] Waiting for messages. To exit press CTRL+C')
channel.start_consuming()
```

Сообщение Hello World! успешно получено.

![Получение сообщения](task2-consumer.png)

---

## Задание 3. Подготовка HA-кластера

В качестве второго узла использована существующая виртуальная машина Sparta.

На обеих виртуальных машинах настроен файл /etc/hosts:

```text
192.168.56.10 rmq01
192.168.56.11 Sparta
```

Проверена доступность серверов по IP-адресам и именам. Потери пакетов отсутствуют.

На Sparta установлен RabbitMQ и включён Management Plugin.

Выполнена синхронизация Erlang Cookie между узлами с использованием SCP.

Для присоединения Sparta к кластеру выполнены команды:

```bash
sudo rabbitmqctl stop_app
sudo rabbitmqctl reset
sudo rabbitmqctl join_cluster rabbit@rmq01
sudo rabbitmqctl start_app
```

### Узлы кластера

В веб-интерфейсе отображаются два работающих узла: rabbit@rmq01 и rabbit@Sparta.

![Узлы кластера](task3-cluster.png)

### Настройка политики HA

Создана политика зеркалирования всех классических очередей:

```bash
sudo rabbitmqctl set_policy ha-all ".*" '{"ha-mode":"all","ha-sync-mode":"automatic"}' --apply-to queues
```

Проверка политики:

```bash
sudo rabbitmqctl list_policies
```

![Политика ha-all](task3-policy.png)

### Вывод cluster_status на Sparta

```text
Cluster status of node rabbit@Sparta ...
Basics

Cluster name: rabbit@Sparta
Total CPU cores available cluster-wide: 6

Disk Nodes

rabbit@Sparta
rabbit@rmq01

Running Nodes

rabbit@Sparta
rabbit@rmq01

Versions

rabbit@Sparta: RabbitMQ 3.12.1 on Erlang 25.3.2.8
rabbit@rmq01: RabbitMQ 3.12.1 on Erlang 25.3.2.8

CPU Cores

Node: rabbit@Sparta, available CPU cores: 4
Node: rabbit@rmq01, available CPU cores: 2

Maintenance status

Node: rabbit@Sparta, status: not under maintenance
Node: rabbit@rmq01, status: not under maintenance

Alarms

(none)

Network Partitions

(none)

Listeners

Node: rabbit@Sparta, interface: [::], port: 15672, protocol: http, purpose: HTTP API
Node: rabbit@Sparta, interface: [::], port: 25672, protocol: clustering, purpose: inter-node and CLI tool communication
Node: rabbit@Sparta, interface: [::], port: 5672, protocol: amqp, purpose: AMQP 0-9-1 and AMQP 1.0
Node: rabbit@rmq01, interface: [::], port: 15672, protocol: http, purpose: HTTP API
Node: rabbit@rmq01, interface: [::], port: 25672, protocol: clustering, purpose: inter-node and CLI tool communication
Node: rabbit@rmq01, interface: [::], port: 5672, protocol: amqp, purpose: AMQP 0-9-1 and AMQP 1.0

Feature flags

Flag: classic_mirrored_queue_version, state: enabled
Flag: classic_queue_type_delivery_support, state: enabled
Flag: direct_exchange_routing_v2, state: enabled
Flag: drop_unroutable_metric, state: enabled
Flag: empty_basic_get_metric, state: enabled
Flag: feature_flags_v2, state: enabled
Flag: implicit_default_bindings, state: enabled
Flag: listener_records_in_ets, state: enabled
Flag: maintenance_mode_status, state: enabled
Flag: quorum_queue, state: enabled
Flag: restart_streams, state: enabled
Flag: stream_queue, state: enabled
Flag: stream_sac_coordinator_unblock_group, state: enabled
Flag: stream_single_active_consumer, state: enabled
Flag: tracking_records_in_ets, state: enabled
Flag: user_limits, state: enabled
Flag: virtual_host_metadata, state: enabled
```

### Вывод cluster_status на rmq01

```text
Cluster status of node rabbit@rmq01 ...
Basics

Cluster name: rabbit@rmq01
Total CPU cores available cluster-wide: 6

Disk Nodes

rabbit@Sparta
rabbit@rmq01

Running Nodes

rabbit@Sparta
rabbit@rmq01

Versions

rabbit@Sparta: RabbitMQ 3.12.1 on Erlang 25.3.2.8
rabbit@rmq01: RabbitMQ 3.12.1 on Erlang 25.3.2.8

CPU Cores

Node: rabbit@Sparta, available CPU cores: 4
Node: rabbit@rmq01, available CPU cores: 2

Maintenance status

Node: rabbit@Sparta, status: not under maintenance
Node: rabbit@rmq01, status: not under maintenance

Alarms

(none)

Network Partitions

(none)

Listeners

Node: rabbit@Sparta, interface: [::], port: 15672, protocol: http, purpose: HTTP API
Node: rabbit@Sparta, interface: [::], port: 25672, protocol: clustering, purpose: inter-node and CLI tool communication
Node: rabbit@Sparta, interface: [::], port: 5672, protocol: amqp, purpose: AMQP 0-9-1 and AMQP 1.0
Node: rabbit@rmq01, interface: [::], port: 15672, protocol: http, purpose: HTTP API
Node: rabbit@rmq01, interface: [::], port: 25672, protocol: clustering, purpose: inter-node and CLI tool communication
Node: rabbit@rmq01, interface: [::], port: 5672, protocol: amqp, purpose: AMQP 0-9-1 and AMQP 1.0

Feature flags

Flag: classic_mirrored_queue_version, state: enabled
Flag: classic_queue_type_delivery_support, state: enabled
Flag: direct_exchange_routing_v2, state: enabled
Flag: drop_unroutable_metric, state: enabled
Flag: empty_basic_get_metric, state: enabled
Flag: feature_flags_v2, state: enabled
Flag: implicit_default_bindings, state: enabled
Flag: listener_records_in_ets, state: enabled
Flag: maintenance_mode_status, state: enabled
Flag: quorum_queue, state: enabled
Flag: restart_streams, state: enabled
Flag: stream_queue, state: enabled
Flag: stream_sac_coordinator_unblock_group, state: enabled
Flag: stream_single_active_consumer, state: enabled
Flag: tracking_records_in_ets, state: enabled
Flag: user_limits, state: enabled
Flag: virtual_host_metadata, state: enabled
```

### Проверка зеркалирования очереди

Повторно запущен producer.py.

Проверено состояние очереди:

```bash
sudo rabbitmqctl list_queues name messages_ready policy pid slave_pids synchronised_slave_pids
```

Очередь hello содержит одно сообщение. Основной узел — rabbit@rmq01, синхронизированная зеркальная копия — rabbit@Sparta.

### Получение сообщений на обоих узлах

На каждой виртуальной машине выполнена команда:

```bash
rabbitmqadmin -H 127.0.0.1 get queue=hello ackmode=ack_requeue_true
```

Параметр ack_requeue_true позволяет вернуть сообщение в очередь после чтения.

Результат на rmq01:

![Получение сообщения на rmq01](task3-get-rmq01.png)

Результат на Sparta:

![Получение сообщения на Sparta](task3-get-sparta.png)

Скриншоты чтения на обоих узлах дополнительно сделаны после восстановления кластера.

### Проверка отказоустойчивости

На первом узле rmq01 остановлена служба RabbitMQ:

```bash
sudo systemctl stop rabbitmq-server
systemctl is-active rabbitmq-server
```

Результат:

```text
inactive
```

В скрипте consumer.py изменён адрес подключения на второй узел:

```python
host='192.168.56.11',
```

После запуска скрипта сообщение успешно получено со Sparta:

```text
[*] Waiting for messages. To exit press CTRL+C
[x] Received Hello World!
```

![Проверка отказоустойчивости](task3-failover.png)

После завершения проверки RabbitMQ на rmq01 снова запущен:

```bash
sudo systemctl start rabbitmq-server
```

Проверено восстановление обоих узлов кластера. Временные копии Erlang Cookie удалены.

---

## Итог

Все три задания выполнены.

Установлен RabbitMQ, настроена отправка и получение сообщений через Python и Pika, создан кластер из двух узлов, настроена политика зеркалирования ha-all.

Успешно проверена доступность сообщения после штатной остановки первого узла RabbitMQ.

Для учебного задания использована версия RabbitMQ 3.12.1, поскольку в RabbitMQ 4.x классическое зеркалирование очередей удалено.
