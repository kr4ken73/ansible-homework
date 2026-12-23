# Домашнее задание к занятию «ELK» — Власов Николай

## Описание стенда

- Виртуализация: Oracle VM VirtualBox
- ОС: Ubuntu 24.04.5 LTS
- Имя сервера: Sparta
- CPU: 4 ядра
- RAM: 28 ГБ
- Диск: 60 ГБ
- Elasticsearch, Kibana, Logstash, Filebeat: 8.19.26

Все компоненты развёрнуты в Docker и подключены к общей сети elk-net.

В связи с недоступностью APT-репозитория Elastic (ошибка 403 Forbidden) использованы официальные Docker-образы.

---

## Задание 1. Elasticsearch

Установлен и запущен Elasticsearch. Имя кластера изменено на `sparta-elk-7391`.

Проверка состояния кластера:

```bash
curl -X GET 'localhost:9200/_cluster/health?pretty'
```

Статус yellow связан с отсутствием возможности разместить реплики шардов в одноузловом кластере. Все первичные шарды активны.

![Elasticsearch](task1-elasticsearch.png)

---

## Задание 2. Kibana

Установлена и запущена Kibana. Настроено подключение к Elasticsearch.

В разделе Dev Tools выполнен запрос:

```http
GET /_cluster/health?pretty
```

Получен успешный ответ 200 OK.

![Kibana](task2-kibana.png)

---

## Задание 3. Logstash

Установлены и запущены Logstash и Nginx.

Настроена передача access-логов Nginx в Elasticsearch через Logstash.

Схема передачи данных:

Nginx → Logstash → Elasticsearch → Kibana

Конфигурация Logstash:

```ruby
input {
  file {
    path => "/var/log/nginx/access.log"
    start_position => "beginning"
  }
}

output {
  elasticsearch {
    hosts => ["http://elasticsearch:9200"]
    index => "nginx-logstash-%{+yyyy.MM.dd}"
    ilm_enabled => false
  }
  stdout {
    codec => rubydebug
  }
}
```

В Kibana создано представление Nginx Logstash с шаблоном индекса `nginx-logstash-*`.

Получены две записи с HTTP-кодами 200 и 404.

![Logstash](task3-logstash.png)

---

## Задание 4. Filebeat

Установлен и запущен Filebeat. Контейнер Logstash остановлен.

Настроена прямая передача логов Nginx в Elasticsearch.

Схема передачи данных:

Nginx → Filebeat → Elasticsearch → Kibana

Конфигурация Filebeat:

```yaml
filebeat.inputs:
  - type: filestream
    id: nginx-access
    enabled: true
    paths:
      - /var/log/nginx/access.log
    tags: ["nginx", "filebeat"]

output.elasticsearch:
  hosts: ["http://elasticsearch:9200"]

setup.kibana:
  host: "http://kibana:5601"
```

Для проверки сгенерировано 20 дополнительных HTTP-запросов:

```bash
for i in {1..20}; do curl -s -o /dev/null http://127.0.0.1:8088/filebeat-test-$i; done
```

В Kibana создано представление Nginx Filebeat с шаблоном `filebeat-*`.

Получено 22 записи. Поле `agent.type` подтверждает получение логов через Filebeat.

![Filebeat](task4-filebeat.png)

---

## Итог

Все четыре задания выполнены. Проверена передача журналов Nginx в Elasticsearch через Logstash и Filebeat.
