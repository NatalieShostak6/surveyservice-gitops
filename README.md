# surveyservice-gitops

Репозиторій конфігурації застосунку
[SurveyService](https://github.com/NatalieShostak6/SurveyService), лабораторна
робота №5 «GitOps: розгортання проєкту через Argo CD».

Бажаний стан кластера описаний тут, у Git. Argo CD у кластері сам приводить
кластер до цього стану: ні `helm upgrade --install`, ні `kubectl apply` для
застосунку більше не виконуються. Будь-яка зміна — це commit і push у `main`.

| Репозиторій | Відповідає за |
|---|---|
| [SurveyService](https://github.com/NatalieShostak6/SurveyService) | код, тести, CI, образи в ghcr.io (теги `1.0.0`, `1.1.0`, …) |
| **surveyservice-gitops** (цей) | що і якої версії розгорнуто в кластері |

## Структура

```
surveyservice-gitops/
├── bootstrap/
│   ├── root-app.yaml           кореневий Application — ЄДИНЕ, що застосовується вручну
│   └── argocd-cm-patch.yaml    опитування Git раз на 30 с замість 2–3 хв
├── argocd-apps/
│   └── surveyservice.yaml      Application застосунку: чарт + values для minikube
├── charts/
│   └── surveyservice/          Helm-чарт з лабораторної №4 (версія 0.2.0)
└── envs/
    └── minikube/
        └── values.yaml         значення для minikube: тег образів, репліки, …
```

## Як це працює (App of Apps)

```
kubectl apply (один раз)
        │
        ▼
Application root ──── стежить за argocd-apps/ ───┐
                                                  ▼
                     Application surveyservice ── стежить за charts/surveyservice
                                                  + envs/minikube/values.yaml
                                                  │
                                                  ▼
                     namespace surveyservice: Deployment, Service, ConfigMap,
                     Secret, PVC (poll-api, vote-api, frontend, PostgreSQL, Redis)
```

- `root` створює всі Application, описані в `argocd-apps/`. Новий файл там —
  новий застосунок у кластері; видалений файл — застосунок видаляється.
- `surveyservice` рендерить чарт з `envs/minikube/values.yaml` і
  синхронізується автоматично (`syncPolicy.automated`, `prune: true`).
- Налаштування самих Application (напр. `selfHeal`) теж змінюються лише
  комітом: `root` має `selfHeal: true` і повертає ручні зміни дочірніх
  Application.

## Розгортання з нуля

Потрібні minikube, kubectl і CLI `argocd`
(`winget install --id argoproj.argocd`). Команди — для PowerShell з кореня
цього репозиторію.

```powershell
# 1. Argo CD v3.6.4 у namespace argocd
kubectl create namespace argocd
kubectl apply -n argocd --server-side --force-conflicts `
  -f https://raw.githubusercontent.com/argoproj/argo-cd/v3.6.4/manifests/install.yaml
kubectl wait --for=condition=available deployment --all -n argocd --timeout=300s

# 2. Опитувати Git раз на 30 с (див. коментар у файлі)
kubectl patch configmap argocd-cm -n argocd --patch-file bootstrap/argocd-cm-patch.yaml
kubectl rollout restart statefulset/argocd-application-controller deployment/argocd-repo-server -n argocd

# 3. Веб-інтерфейс і CLI: в окремому терміналі
kubectl port-forward svc/argocd-server -n argocd 8080:443
#    https://localhost:8080, користувач admin
argocd admin initial-password -n argocd
argocd login localhost:8080 --username admin --insecure
argocd account update-password
kubectl delete secret argocd-initial-admin-secret -n argocd

# 4. Кореневий Application — єдиний об'єкт, що застосовується вручну
kubectl apply -n argocd -f bootstrap/root-app.yaml
argocd app list
```

Репозиторій публічний, тому підключати його до Argo CD з токеном не
потрібно. Для приватного репозиторію:
`argocd repo add https://github.com/NatalieShostak6/surveyservice-gitops.git --username <нік> --password <токен>`;
токен лишається в Secret у кластері, у Git він не потрапляє.

Відкрити застосунок (окремий термінал, тунель працює, поки відкритий):

```powershell
minikube service surveyservice-frontend -n surveyservice --url
```

## Щоденна робота: зміна через Git

```powershell
# напр. новий тег образів
notepad envs/minikube/values.yaml          # image.tag: "1.1.0"
git commit -am "Реліз 1.1.0"
git push
argocd app get surveyservice --refresh     # не обов'язково: без цього Argo CD помітить коміт за ≤ 40 с
```

Будь-яке значення з `envs/minikube/values.yaml` (репліки, кеш результатів,
тег) доходить до кластера так само. Повний перелік параметрів чарта — у
[`charts/surveyservice/README.md`](charts/surveyservice/README.md).

## Сценарії лабораторної

| Пункт | Що зробити | Що видно |
|---|---|---|
| 5. Оновлення | `image.tag: "1.0.0"` → `"1.1.0"`, commit, push | rolling update, бейдж `v1.1.0` на сторінці, `/api/version/poll` → `1.1.0` |
| 6a. Дрейф | `kubectl scale deployment surveyservice-poll-api -n surveyservice --replicas=5` при `selfHeal: false` | `OutOfSync`, `argocd app diff`: 5 у кластері проти 2 у Git; Argo CD нічого не повертає |
| 6a. selfHeal | `selfHeal: true` в `argocd-apps/surveyservice.yaml`, commit, push | Argo CD повертає 2 репліки; наступний `kubectl scale` скасовується за секунди |
| 6b. Health | `image.tag: "9.9.9"` (такого тегу немає), commit, push | `Synced`, але `Degraded`: нові поди в `ImagePullBackOff`, старі працюють далі |
| 6c. Відкат | `git revert HEAD`, push | знову `Healthy`; `git log` і `argocd app history surveyservice` |

Для `argocd app diff` на Windows потрібна утиліта `diff`, вона є в Git:
`$env:Path += ";C:\Program Files\Git\usr\bin"`.

## Секрети

Паролів і токенів у цьому репозиторії немає. Пароль PostgreSQL і сіль для
хешування виборця генерує сам чарт при першому створенні Secret у кластері.
Argo CD рендерить чарт через `helm template`, де `lookup` не бачить кластера,
тому значення генерувалися б при кожному рендері заново.
`argocd-apps/surveyservice.yaml` ігнорує поле `data` цього Secret
(`ignoreDifferences` + `RespectIgnoreDifferences=true`): Secret не
показується як `OutOfSync`, а пароль, з яким ініціалізовано базу, не
перезаписується.

## Відмінності від розгортання в лабораторній №4

| | Лабораторна №4 | Лабораторна №5 |
|---|---|---|
| Хто розгортає | `helm upgrade --install` вручну | Argo CD з Git, автоматично |
| Файл значень | `values-dev.yaml` / `values-prod.yaml` у чарті | `envs/minikube/values.yaml` |
| Ім'я релізу | `survey` → `survey-surveyservice-*` | `surveyservice` → `surveyservice-*` |
| Відкат | `helm rollback` | `git revert` + push |
| Хук pre-upgrade (міграція БД) | увімкнено | вимкнено: під Argo CD він стає PreSync і виконувався б до створення бази |
| `helm test` | под-тест | Argo CD хуків `test` не виконує |
| `progressDeadlineSeconds` | 600 (типово) | 90: стан Degraded видно за 1,5 хв, а не за 10 |

## Прибрати все

```powershell
kubectl delete application root -n argocd     # каскадно: surveyservice і весь namespace застосунку
kubectl delete namespace surveyservice
kubectl delete -n argocd -f https://raw.githubusercontent.com/argoproj/argo-cd/v3.6.4/manifests/install.yaml
kubectl delete namespace argocd
```
