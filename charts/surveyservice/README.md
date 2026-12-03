# Helm-чарт `surveyservice`

Чарт створено в лабораторній №4 (репозиторій SurveyService,
`charts/surveyservice`) і перенесено сюди в лабораторній №5. Він розгортає
poll-api, vote-api, frontend (nginx), PostgreSQL і Redis.

## Розгортання

Вручну чарт не встановлюється: його рендерить і застосовує Argo CD за
описом в [`argocd-apps/surveyservice.yaml`](../../argocd-apps/surveyservice.yaml),
зі значеннями з [`envs/minikube/values.yaml`](../../envs/minikube/values.yaml).
Як розгорнути все з нуля — у [README репозиторію](../../README.md).

Перевірити чарт локально, без кластера:

```powershell
helm lint charts/surveyservice --strict -f envs/minikube/values.yaml
helm template surveyservice charts/surveyservice -f envs/minikube/values.yaml
```

Значення зливаються так само, як у `helm install -f`: спершу `values.yaml`
чарта, поверх нього — `envs/minikube/values.yaml` (поключово; списки
замінюються повністю).

## Поступовий реліз: Argo Rollouts (версія 0.3.0, лабораторна №6)

`rollout.enabled: true` замінює Deployment сервісів poll-api, vote-api і
frontend на об'єкти `Rollout` (`templates/rollout.yaml`) зі стратегією
canary. PostgreSQL і Redis лишаються Deployment.

- **Под той самий.** Шаблони подів винесено в `_poll-api-pod.tpl`,
  `_vote-api-pod.tpl`, `_frontend-pod.tpl`; їх підключають і Deployment,
  і Rollout. З `rollout.enabled: false` чарт рендерить рівно те саме, що
  версія 0.2.0.
- **Репліки.** Поки сервісами керує Rollout, їх по `rollout.replicas` (4):
  без системи керування трафіком частку нової версії задає кількість
  подів, і кроки 25/50/75 % — це 1, 2 і 3 нові поди з 4.
- **Кроки** — `rollout.canary.steps`: 25 % → ручна пауза (`promote`) →
  50 % → 30 с → 75 % → 30 с → 100 %. Кроки виконуються лише при зміні
  шаблону пода (тег образу, ConfigMap); перше створення Rollout — одразу
  100 %.
- **Контролер** Argo Rollouts встановлює Argo CD з
  [`argocd-apps/argo-rollouts.yaml`](../../argocd-apps/argo-rollouts.yaml).
  Без нього CRD `Rollout` у кластері немає.

```powershell
helm template surveyservice charts/surveyservice -f envs/minikube/values.yaml --set rollout.enabled=true | Select-String "^kind:"
```

## Що змінилося під Argo CD (версія 0.2.0)

- **`progressDeadlineSeconds`** — новий параметр для Deployment сервісів
  застосунку. Argo CD вважає Deployment `Degraded`, коли rollout перевищив
  цей строк. Для minikube — 90 с замість типових 600.
- **`image.tag`** за замовчуванням порожній (тобто `appVersion`): тег задає
  файл значень середовища.
- **Secret.** Argo CD рендерить чарт через `helm template`, `lookup` там
  нічого не знаходить, і пароль генерується при кожному рендері. Тому
  Application ігнорує поле `data` цього Secret (`ignoreDifferences`),
  а значення лишаються ті, що згенеровано при першому створенні.
- **Хук `pre-upgrade`** Argo CD перетворює на `PreSync`, який виконується
  перед кожною синхронізацією, зокрема першою, коли бази ще немає. Для
  minikube він вимкнений (`hooks.dbMigrate.enabled: false`); схему порожньої
  бази створює образ postgres.
- **Под `helm.sh/hook: test`** Argo CD не створює: хуків `test` у нього немає.

## `version` і `appVersion`

| Поле | Значення | Що означає в цьому проєкті |
|---|---|---|
| `version` | `0.3.0` | Версія **чарта**: шаблонів, `values.yaml`, хуків. Підвищується за SemVer щоразу, коли змінюється чарт, навіть якщо застосунок той самий (0.1.0 → 0.2.0 при перенесенні під Argo CD, 0.2.0 → 0.3.0 з шаблоном Rollout). Видно в імені пакета `surveyservice-0.3.0.tgz`, у мітці `helm.sh/chart` і в колонці `CHART` команди `helm list`. |
| `appVersion` | `1.0.0` | Версія **застосунку** SurveyService, яку чарт розгортає за замовчуванням: git-тег `v1.0.0` і тег образів `1.0.0` у ghcr.io (їх публікує CI з лабораторної №2). Підставляється, якщо `image.tag` порожній; видно в колонці `APP VERSION` і в мітці `app.kubernetes.io/version`. |

Поля незалежні. Виправили шаблон, а застосунок не змінився: лише
`version` (`0.1.0` → `0.1.1`). Вийшов застосунок `1.1.0`: `appVersion` стає
`1.1.0`, а `version` теж зростає, бо змінився `Chart.yaml`, а пакет із
тією самою версією вдруге не публікують.

`appVersion` — довідкове поле. Фактичний тег образів задає `image.tag`
в `envs/minikube/values.yaml`, а мітка `app.kubernetes.io/version` лишається
`1.0.0`, бо це поле чарта. Фактичний тег видно в образах подів.

## Параметри

| Параметр | Опис | Типове значення (`values.yaml`) |
|---|---|---|
| `nameOverride` | Замінює ім'я чарта в іменах і мітках | `""` |
| `fullnameOverride` | Замінює повне ім'я `<реліз>-surveyservice` | `""` |
| `image.registry` | Реєстр образів poll-api, vote-api, frontend; порожньо — локальні образи | `ghcr.io/natalieshostak6` |
| `image.tag` | Тег, спільний для трьох сервісів; порожньо — `appVersion` | `""` (minikube: `1.0.0`) |
| `image.pullPolicy` | Політика завантаження образів застосунку | `IfNotPresent` |
| `progressDeadlineSeconds` | Строк rollout без прогресу для poll-api, vote-api, frontend; після нього Deployment (або Rollout) `Degraded` | `600` (minikube: `90`) |
| `rollout.enabled` | Rollout (Argo Rollouts, canary) замість Deployment для poll-api, vote-api, frontend | `false` |
| `rollout.replicas` | Репліки кожного з трьох сервісів під керуванням Rollout (замість `*.replicaCount`) | `4` |
| `rollout.canary.maxSurge` / `.maxUnavailable` | Скільки подів понад `replicas` можна створити / скільки може бути недоступно на кроці | `1` / `0` |
| `rollout.canary.steps` | Кроки canary: `setWeight`, `pause: {}` (ручна), `pause: {duration: …}` | 25 % → пауза → 50 % → 30 с → 75 % → 30 с |
| `pollApi.replicaCount` | Кількість реплік poll-api | `1` (minikube: `2`) |
| `pollApi.image.repository` | Репозиторій образу poll-api | `surveyservice-poll-api` |
| `pollApi.service.port` | Порт Service poll-api (ClusterIP) | `3001` |
| `pollApi.resources` | requests / limits poll-api | 50m, 64Mi / 300m, 256Mi |
| `voteApi.replicaCount` | Кількість реплік vote-api | `1` (minikube: `2`) |
| `voteApi.image.repository` | Репозиторій образу vote-api | `surveyservice-vote-api` |
| `voteApi.service.port` | Порт Service vote-api (ClusterIP) | `3002` |
| `voteApi.resources` | requests / limits vote-api | 50m, 64Mi / 300m, 256Mi |
| `frontend.replicaCount` | Кількість реплік frontend | `1` (minikube: `2`) |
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
| `hooks.dbMigrate.enabled` | Хук pre-upgrade з міграцією схеми | `true` (minikube: `false`) |
| `tests.image.repository` / `.tag` | Образ для `helm test` | `busybox` / `1.37` |

Пароль PostgreSQL застосовується лише при першій ініціалізації тому: змінити
його оновленням релізу не можна, база збереже старий.

## Відмінності від маніфестів лабораторної №3

| | Лабораторна №3 (`k8s/`) | Чарт |
|---|---|---|
| Namespace | Об'єкт у `00-namespace.yaml` | Не входить до чарта: створює Argo CD (`CreateNamespace=true`) |
| Імена об'єктів | Фіксовані: `poll-api`, `postgres` | З імені релізу: `surveyservice-poll-api` |
| Мітки | `app.kubernetes.io/name: poll-api` | Спільний набір з `_helpers.tpl` + `instance`, `component`, `helm.sh/chart` |
| Образи | Локальні, `minikube image load` | ghcr.io: на чистому кластері нічого підвантажувати не треба |
| Репліки API | 2 | `replicaCount` у values (minikube: 2) |
| NodePort | Фіксований `30080` | Призначає Kubernetes: інакше другий реліз у кластері не встановиться |
| Secret | Навчальні паролі у файлі | Значення з `values`, порожні — генеруються |
| nginx.conf | Вбудований в образ frontend | Ключ у ConfigMap релізу: upstream з іменами Service релізу |
| Ingress | Завжди | Лише з `ingress.enabled` |

## Структура

```
charts/surveyservice/
├── Chart.yaml                     метадані: name, version, appVersion
├── values.yaml                    типові значення
├── files/
│   ├── 01-schema.sql              копія db/init/01-schema.sql з репозиторію SurveyService
│   └── nginx.conf                 конфіг nginx; проходить через tpl
└── templates/
    ├── _helpers.tpl               імена, мітки, образи, значення Secret
    ├── _*-pod.tpl                 шаблони подів poll-api, vote-api, frontend
    ├── NOTES.txt                  підказка після helm install (Argo CD її не показує)
    ├── configmap.yaml, secret.yaml, postgres-init-configmap.yaml
    ├── postgres-pvc.yaml, redis-pvc.yaml
    ├── *-service.yaml             Service для п'яти компонентів
    ├── *-deployment.yaml          Deployment для п'яти компонентів
    ├── rollout.yaml               Rollout замість Deployment трьох сервісів (rollout.enabled)
    ├── ingress.yaml               (ingress.enabled)
    ├── hooks/db-migrate-job.yaml  хук pre-upgrade (hooks.dbMigrate.enabled)
    └── tests/test-app.yaml        тест для helm test
```
