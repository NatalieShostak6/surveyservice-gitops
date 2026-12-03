# Helm-чарт `surveyservice`

Лабораторна робота №4. Чарт розгортає той самий застосунок, що й маніфести
`k8s/` з лабораторної №3: poll-api, vote-api, frontend (nginx), PostgreSQL і
Redis, з тими самими Service, Deployment, ConfigMap, Secret, PVC та Ingress.

## Встановлення

Чарт ставиться на чистий кластер однією командою: образи беруться з
публічного ghcr.io, namespace створює сам Helm.

```powershell
# dev (типові значення)
helm install survey ./charts/surveyservice -n surveyservice --create-namespace `
  -f ./charts/surveyservice/values-dev.yaml

# prod
helm install survey ./charts/surveyservice -n surveyservice --create-namespace `
  -f ./charts/surveyservice/values-prod.yaml
```

Для prod потрібне доповнення Ingress: `minikube addons enable ingress`.
Власні паролі замість згенерованих:
`--set secrets.postgresPassword=$env:PG_PASSWORD --set secrets.voteSalt=$env:VOTE_SALT`.

Інші команди:

```powershell
helm lint ./charts/surveyservice --strict                     # перевірка
helm template survey ./charts/surveyservice -f ./charts/surveyservice/values-prod.yaml   # рендер без кластера
helm upgrade survey ./charts/surveyservice -n surveyservice -f ./charts/surveyservice/values-prod.yaml
helm history survey -n surveyservice
helm rollback survey 1 -n surveyservice
helm test survey -n surveyservice --logs
helm uninstall survey -n surveyservice
```

Як відкрити застосунок після встановлення, Helm виводить сам (`templates/NOTES.txt`).

## `version` і `appVersion`

| Поле | Значення | Що означає в цьому проєкті |
|---|---|---|
| `version` | `0.1.0` | Версія **чарта**: шаблонів, `values.yaml`, хуків. Підвищується за SemVer щоразу, коли змінюється чарт, навіть якщо застосунок той самий. Видно в імені пакета `surveyservice-0.1.0.tgz`, у мітці `helm.sh/chart` і в колонці `CHART` команди `helm list`. |
| `appVersion` | `1.0.0` | Версія **застосунку** SurveyService, яку чарт розгортає за замовчуванням: git-тег `v1.0.0` і тег образів `1.0.0` у ghcr.io (їх публікує CI з лабораторної №2). Підставляється, якщо `image.tag` порожній; видно в колонці `APP VERSION` і в мітці `app.kubernetes.io/version`. |

Поля незалежні. Виправили шаблон, а застосунок не змінився: лише
`version` (`0.1.0` → `0.1.1`). Вийшов застосунок `1.1.0`: `appVersion` стає
`1.1.0`, а `version` теж зростає, бо змінився `Chart.yaml`, а пакет із
тією самою версією вдруге не публікують.

`appVersion` — довідкове поле. Dev-середовище запускає образи `build-9`,
але `helm list` показує `APP VERSION 1.0.0`, бо це поле чарта, а не
фактичний тег. Фактичний тег видно в `helm get values` і в образах подів.

## Середовища

`values.yaml` — типові значення, вони ж dev. `values-dev.yaml` явно фіксує
dev-параметри, `values-prod.yaml` перевизначає їх для production.

| Параметр | dev | prod |
|---|---|---|
| Тег образів | `build-9` (збірка з `main`) | `1.0.0` (git-тег `v1.0.0`) |
| Репліки poll-api / vote-api / frontend | 1 / 1 / 1 | 3 / 3 / 3 |
| Ресурси API (requests → limits) | 50m, 64Mi → 300m, 256Mi | 100m, 128Mi → 500m, 384Mi |
| Ресурси PostgreSQL | 100m, 128Mi → 500m, 512Mi | 250m, 256Mi → 1, 1Gi |
| Ingress | вимкнено | `surveyservice.local` |
| Кеш результатів | 5 с | 15 с |

Порівняти середовища без кластера:

```powershell
helm template survey ./charts/surveyservice -f ./charts/surveyservice/values-dev.yaml  --output-dir out/lab4/dev
helm template survey ./charts/surveyservice -f ./charts/surveyservice/values-prod.yaml --output-dir out/lab4/prod
git --no-pager diff --no-index --stat out/lab4/dev out/lab4/prod
```

У різниці є й Secret: без кластера `lookup` нічого не знаходить, тому
пароль генерується при кожному рендері заново.

## Пріоритет значень

Від найнижчого до найвищого:

1. `values.yaml` самого чарта;
2. файли `-f` / `--values` у порядку, в якому їх вказано: кожен наступний
   перекриває попередній;
3. `--set`, `--set-string`, `--set-json`, `--set-file`: найвищий пріоритет.

Словники зливаються поключово, тому `-f values-prod.yaml` змінює лише
вказані в ньому ключі, а решта лишається з `values.yaml`. Списки не
зливаються, а замінюються повністю.

Якщо в `helm upgrade` передано хоча б один `-f` або `--set`, значення
попередньої ревізії **не** переносяться: Helm обчислює їх заново з
`values.yaml` і поточних `-f`/`--set`. Тому тег, заданий через `--set` в
одній ревізії, у наступній зникає, якщо його не передати знову. Зберегти
їх можна через `--reuse-values`. Якщо ж не передати жодних значень, Helm
сам бере значення попередньої ревізії.

```powershell
# replicas: 1 — values.yaml; 3 — values-prod.yaml; 5 — --set перекриває файл
helm template survey ./charts/surveyservice -s templates/poll-api-deployment.yaml `
  -f ./charts/surveyservice/values-prod.yaml --set pollApi.replicaCount=5 | Select-String "replicas:|image:"
```

## Параметри

| Параметр | Опис | Типове значення (dev) |
|---|---|---|
| `nameOverride` | Замінює ім'я чарта в іменах і мітках | `""` |
| `fullnameOverride` | Замінює повне ім'я `<реліз>-surveyservice` | `""` |
| `image.registry` | Реєстр образів poll-api, vote-api, frontend; порожньо — локальні образи | `ghcr.io/natalieshostak6` |
| `image.tag` | Тег, спільний для трьох сервісів; порожньо — `appVersion` | `build-9` |
| `image.pullPolicy` | Політика завантаження образів застосунку | `IfNotPresent` |
| `pollApi.replicaCount` | Кількість реплік poll-api | `1` |
| `pollApi.image.repository` | Репозиторій образу poll-api | `surveyservice-poll-api` |
| `pollApi.service.port` | Порт Service poll-api (ClusterIP) | `3001` |
| `pollApi.resources` | requests / limits poll-api | 50m, 64Mi / 300m, 256Mi |
| `voteApi.replicaCount` | Кількість реплік vote-api | `1` |
| `voteApi.image.repository` | Репозиторій образу vote-api | `surveyservice-vote-api` |
| `voteApi.service.port` | Порт Service vote-api (ClusterIP) | `3002` |
| `voteApi.resources` | requests / limits vote-api | 50m, 64Mi / 300m, 256Mi |
| `frontend.replicaCount` | Кількість реплік frontend | `1` |
| `frontend.image.repository` | Репозиторій образу frontend | `surveyservice-frontend` |
| `frontend.service.type` | Тип Service frontend | `NodePort` |
| `frontend.service.port` | Порт Service frontend | `80` |
| `frontend.service.nodePort` | Фіксований порт вузла; порожньо — призначає Kubernetes | `""` |
| `frontend.resources` | requests / limits frontend | 25m, 32Mi / 200m, 128Mi |
| `postgres.image.repository` / `.tag` | Образ PostgreSQL | `postgres` / `16-alpine` |
| `postgres.service.port` | Порт Service PostgreSQL | `5432` |
| `postgres.persistence.enabled` | Створювати PVC; `false` — `emptyDir` | `true` |
| `postgres.persistence.size` | Розмір тому | `1Gi` |
| `postgres.persistence.storageClass` | StorageClass; порожньо — типовий у кластері | `""` |
| `postgres.resources` | requests / limits PostgreSQL | 100m, 128Mi / 500m, 512Mi |
| `redis.image.repository` / `.tag` | Образ Redis | `redis` / `7-alpine` |
| `redis.service.port` | Порт Service Redis | `6379` |
| `redis.persistence.enabled` | Створювати PVC; `false` — `emptyDir` | `true` |
| `redis.persistence.size` | Розмір тому | `512Mi` |
| `redis.persistence.storageClass` | StorageClass | `""` |
| `redis.resources` | requests / limits Redis | 50m, 64Mi / 250m, 256Mi |
| `config.postgresDb` | Ім'я бази | `surveydb` |
| `config.postgresUser` | Користувач бази | `survey` |
| `config.pgPoolMax` | Пул з'єднань до PostgreSQL на под API | `5` |
| `config.resultsCacheSeconds` | Скільки секунд кешувати результати в Redis | `5` |
| `config.voteTtlSeconds` | Строк позначки «вже голосував», с | `2592000` |
| `secrets.postgresPassword` | Пароль PostgreSQL; порожньо — згенерувати і зберігати між оновленнями | `""` |
| `secrets.voteSalt` | Сіль для хешування виборця; порожньо — згенерувати | `""` |
| `ingress.enabled` | Створювати Ingress | `false` |
| `ingress.className` | IngressClass | `nginx` |
| `ingress.host` | Доменне ім'я | `surveyservice.local` |
| `ingress.annotations` | Додаткові анотації Ingress | `{}` |
| `hooks.dbMigrate.enabled` | Хук pre-upgrade з міграцією схеми | `true` |
| `tests.image.repository` / `.tag` | Образ для `helm test` | `busybox` / `1.37` |

Пароль PostgreSQL застосовується лише при першій ініціалізації тому: змінити
його оновленням релізу не можна, база збереже старий.

## Хук і тест (пункт 9b)

- `templates/hooks/db-migrate-job.yaml` — Job з анотацією
  `helm.sh/hook: pre-upgrade`. Перед кожним `helm upgrade` застосовує
  схему БД (скрипт ідемпотентний) і записує номер ревізії в таблицю
  `schema_migrations`. Якщо Job падає, оновлення зупиняється. Після успіху
  Job видаляється (`hook-delete-policy: hook-succeeded`).
- `templates/tests/test-app.yaml` — под `helm.sh/hook: test`. Проходить
  шлях браузера: frontend → poll-api / vote-api → PostgreSQL і Redis.
  Після тесту под лишається, щоб `helm test --logs` міг прочитати журнал.
  `helm uninstall` хук-об'єкти не видаляє, тому под прибирають окремо:
  `kubectl delete pod -n surveyservice -l app.kubernetes.io/component=test`.

```powershell
kubectl exec -n surveyservice deploy/survey-surveyservice-postgres -- `
  psql -U survey -d surveydb -c "SELECT * FROM schema_migrations"
```

## Відмінності від маніфестів лабораторної №3

| | Лабораторна №3 (`k8s/`) | Чарт |
|---|---|---|
| Namespace | Об'єкт у `00-namespace.yaml` | Не входить до чарта: `-n ... --create-namespace` (рекомендація Helm) |
| Імена об'єктів | Фіксовані: `poll-api`, `postgres` | З імені релізу: `survey-surveyservice-poll-api` |
| Мітки | `app.kubernetes.io/name: poll-api` | Спільний набір з `_helpers.tpl` + `instance`, `component`, `helm.sh/chart` |
| Образи | Локальні, `minikube image load` | ghcr.io: на чистому кластері нічого підвантажувати не треба |
| Репліки API | 2 | dev 1, prod 3 |
| NodePort | Фіксований `30080` | Призначає Kubernetes: інакше другий реліз у кластері не встановиться |
| Secret | Навчальні паролі у файлі | Значення з `values`, порожні — генеруються |
| nginx.conf | Вбудований в образ frontend | Ключ у ConfigMap релізу: upstream з іменами Service релізу |
| Ingress | Завжди | Лише з `ingress.enabled` |

## Структура

```
charts/surveyservice/
├── Chart.yaml                     метадані: name, version, appVersion
├── values.yaml                    типові значення (dev)
├── values-dev.yaml                середовище розробки
├── values-prod.yaml               production
├── files/
│   ├── 01-schema.sql              копія db/init/01-schema.sql (scripts/sync-schema-configmap.sh)
│   └── nginx.conf                 конфіг nginx; проходить через tpl
└── templates/
    ├── _helpers.tpl               імена, мітки, образи, значення Secret
    ├── NOTES.txt                  підказка після встановлення
    ├── configmap.yaml             ← k8s/01-configmap.yaml
    ├── secret.yaml                ← k8s/02-secret.yaml
    ├── postgres-init-configmap.yaml ← k8s/03-…
    ├── postgres-pvc.yaml          ← k8s/04-…  (postgres.persistence.enabled)
    ├── redis-pvc.yaml             ← k8s/05-…  (redis.persistence.enabled)
    ├── postgres-service.yaml      ← k8s/10-…
    ├── redis-service.yaml         ← k8s/11-…
    ├── poll-api-service.yaml      ← k8s/12-…
    ├── vote-api-service.yaml      ← k8s/13-…
    ├── frontend-service.yaml      ← k8s/14-…
    ├── postgres-deployment.yaml   ← k8s/20-…
    ├── redis-deployment.yaml      ← k8s/21-…
    ├── poll-api-deployment.yaml   ← k8s/22-…
    ├── vote-api-deployment.yaml   ← k8s/23-…
    ├── frontend-deployment.yaml   ← k8s/24-…
    ├── ingress.yaml               ← k8s/30-…  (ingress.enabled)
    ├── hooks/db-migrate-job.yaml  хук pre-upgrade
    └── tests/test-app.yaml        тест релізу
```
