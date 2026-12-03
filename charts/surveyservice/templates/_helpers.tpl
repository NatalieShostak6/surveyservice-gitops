{{/*
Пункт 5a: спільні іменовані шаблони. Файл починається з «_», тому Helm
не рендерить його як маніфест — лише надає шаблони для include.
*/}}

{{/*
Коротке ім'я чарта. Можна перевизначити через nameOverride.
Обрізається до 63 символів — межа довжини імен і міток у Kubernetes.
*/}}
{{- define "surveyservice.name" -}}
{{- default .Chart.Name .Values.nameOverride | trunc 63 | trimSuffix "-" }}
{{- end }}

{{/*
Повне ім'я об'єктів релізу: <реліз>-<чарт>, напр. survey-surveyservice.
Якщо ім'я релізу вже містить ім'я чарта, воно не дублюється.
Саме завдяки цьому чарт можна встановити двічі в один кластер (пункт 3c):
імена об'єктів двох релізів не збігаються.
*/}}
{{- define "surveyservice.fullname" -}}
{{- if .Values.fullnameOverride }}
{{- .Values.fullnameOverride | trunc 63 | trimSuffix "-" }}
{{- else }}
{{- $name := default .Chart.Name .Values.nameOverride }}
{{- if contains $name .Release.Name }}
{{- .Release.Name | trunc 63 | trimSuffix "-" }}
{{- else }}
{{- printf "%s-%s" .Release.Name $name | trunc 63 | trimSuffix "-" }}
{{- end }}
{{- end }}
{{- end }}

{{/*
Повне ім'я об'єкта окремого компонента: <повне ім'я>-<компонент>,
напр. survey-surveyservice-poll-api.
Виклик: include "surveyservice.componentName" (dict "root" . "component" "poll-api")
*/}}
{{- define "surveyservice.componentName" -}}
{{- printf "%s-%s" (include "surveyservice.fullname" .root) .component | trunc 63 | trimSuffix "-" }}
{{- end }}

{{/*
Імена спільних ConfigMap і Secret — на них посилаються кілька шаблонів.
*/}}
{{- define "surveyservice.configMapName" -}}
{{- include "surveyservice.componentName" (dict "root" . "component" "config") }}
{{- end }}

{{- define "surveyservice.secretName" -}}
{{- include "surveyservice.componentName" (dict "root" . "component" "secret") }}
{{- end }}

{{/*
Мітка helm.sh/chart: ім'я та версія чарта.
*/}}
{{- define "surveyservice.chart" -}}
{{- printf "%s-%s" .Chart.Name .Chart.Version | replace "+" "_" | trunc 63 | trimSuffix "-" }}
{{- end }}

{{/*
Мітки-селектори: за ними Service і Deployment знаходять поди саме цього
релізу. Набір незмінний — selector Deployment не можна змінити після
створення, тому версії й чарта тут немає.
До них у шаблоні компонента додається app.kubernetes.io/component.
*/}}
{{- define "surveyservice.selectorLabels" -}}
app.kubernetes.io/name: {{ include "surveyservice.name" . }}
app.kubernetes.io/instance: {{ .Release.Name }}
{{- end }}

{{/*
Повний набір міток для metadata.labels усіх об'єктів чарта.
*/}}
{{- define "surveyservice.labels" -}}
helm.sh/chart: {{ include "surveyservice.chart" . }}
{{ include "surveyservice.selectorLabels" . }}
app.kubernetes.io/version: {{ .Chart.AppVersion | quote }}
app.kubernetes.io/managed-by: {{ .Release.Service }}
app.kubernetes.io/part-of: surveyservice
{{- end }}

{{/*
Повна адреса образу сервісу застосунку: <реєстр>/<репозиторій>:<тег>.
Тег спільний для poll-api, vote-api і frontend; порожній — appVersion.
Виклик: include "surveyservice.appImage" (dict "root" . "repository" .Values.pollApi.image.repository)
*/}}
{{- define "surveyservice.appImage" -}}
{{- $tag := .root.Values.image.tag | default .root.Chart.AppVersion | toString }}
{{- if .root.Values.image.registry }}
{{- printf "%s/%s:%s" (trimSuffix "/" .root.Values.image.registry) .repository $tag }}
{{- else }}
{{- printf "%s:%s" .repository $tag }}
{{- end }}
{{- end }}

{{/*
Значення для Secret (вже в base64), за пріоритетом:
  1) задане у values (--set secrets.xxx=...);
  2) наявне в Secret у кластері — щоб upgrade не змінював пароль;
  3) новий випадковий рядок — лише при першому встановленні.
*/}}
{{- define "surveyservice.secretValue" -}}
{{- if .value }}
{{- .value | toString | b64enc }}
{{- else if .existing }}
{{- .existing }}
{{- else }}
{{- randAlphaNum 32 | b64enc }}
{{- end }}
{{- end }}
