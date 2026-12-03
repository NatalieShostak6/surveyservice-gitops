{{/*
Шаблон пода poll-api (spec.template). Спільний для Deployment
(poll-api-deployment.yaml) і Rollout (rollout.yaml): контейнер, змінні,
проби й ресурси однакові, різниться лише спосіб оновлення.
Виклик: include "surveyservice.pollApi.podTemplate" . | nindent 4
*/}}
{{- define "surveyservice.pollApi.podTemplate" -}}
{{- $cfg := include "surveyservice.configMapName" . -}}
metadata:
  labels:
    {{- include "surveyservice.labels" . | nindent 4 }}
    app.kubernetes.io/component: poll-api
  annotations:
    {{- /* Зміна ConfigMap змінює хеш і запускає rolling update — інакше поди лишились би зі старими змінними */}}
    checksum/config: {{ include (print $.Template.BasePath "/configmap.yaml") . | sha256sum }}
spec:
  terminationGracePeriodSeconds: 30
  containers:
    - name: poll-api
      image: {{ include "surveyservice.appImage" (dict "root" . "repository" .Values.pollApi.image.repository) | quote }}
      imagePullPolicy: {{ .Values.image.pullPolicy }}
      ports:
        - name: http
          containerPort: 3001
      env:
        - name: POSTGRES_HOST
          valueFrom:
            configMapKeyRef:
              name: {{ $cfg }}
              key: POSTGRES_HOST
        - name: POSTGRES_PORT
          valueFrom:
            configMapKeyRef:
              name: {{ $cfg }}
              key: POSTGRES_PORT
        - name: POSTGRES_DB
          valueFrom:
            configMapKeyRef:
              name: {{ $cfg }}
              key: POSTGRES_DB
        - name: POSTGRES_USER
          valueFrom:
            configMapKeyRef:
              name: {{ $cfg }}
              key: POSTGRES_USER
        - name: PG_POOL_MAX
          valueFrom:
            configMapKeyRef:
              name: {{ $cfg }}
              key: PG_POOL_MAX
        - name: POSTGRES_PASSWORD
          valueFrom:
            secretKeyRef:
              name: {{ include "surveyservice.secretName" . }}
              key: POSTGRES_PASSWORD
        {{- /* $(VAR) — підстановка самого Kubernetes зі змінних, оголошених вище */}}
        - name: DATABASE_URL
          value: postgres://$(POSTGRES_USER):$(POSTGRES_PASSWORD)@$(POSTGRES_HOST):$(POSTGRES_PORT)/$(POSTGRES_DB)
        - name: PORT
          value: "3001"
        - name: POD_NAME
          valueFrom:
            fieldRef:
              fieldPath: metadata.name
      resources:
        {{- toYaml .Values.pollApi.resources | nindent 8 }}
      livenessProbe:
        httpGet:
          path: /health/live
          port: http
        initialDelaySeconds: 10
        periodSeconds: 15
        timeoutSeconds: 3
        failureThreshold: 3
      readinessProbe:
        httpGet:
          path: /health/ready
          port: http
        initialDelaySeconds: 3
        periodSeconds: 5
        timeoutSeconds: 3
        failureThreshold: 3
      startupProbe:
        httpGet:
          path: /health/live
          port: http
        periodSeconds: 3
        failureThreshold: 20
      {{- /* Пауза перед SIGTERM, поки kube-proxy прибирає под з балансування */}}
      lifecycle:
        preStop:
          sleep:
            seconds: 5
      {{- /* Числовий UID: runAsNonRoot не може перевірити користувача, заданого в образі іменем */}}
      securityContext:
        allowPrivilegeEscalation: false
        runAsNonRoot: true
        runAsUser: 1000
        runAsGroup: 1000
        capabilities:
          drop: ["ALL"]
{{- end }}
