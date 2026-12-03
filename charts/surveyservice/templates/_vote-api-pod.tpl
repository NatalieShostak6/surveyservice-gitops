{{/*
Шаблон пода vote-api (spec.template). Спільний для Deployment
(vote-api-deployment.yaml) і Rollout (rollout.yaml).
Виклик: include "surveyservice.voteApi.podTemplate" . | nindent 4
*/}}
{{- define "surveyservice.voteApi.podTemplate" -}}
{{- $cfg := include "surveyservice.configMapName" . -}}
{{- $secret := include "surveyservice.secretName" . -}}
metadata:
  labels:
    {{- include "surveyservice.labels" . | nindent 4 }}
    app.kubernetes.io/component: vote-api
  annotations:
    checksum/config: {{ include (print $.Template.BasePath "/configmap.yaml") . | sha256sum }}
spec:
  terminationGracePeriodSeconds: 30
  containers:
    - name: vote-api
      image: {{ include "surveyservice.appImage" (dict "root" . "repository" .Values.voteApi.image.repository) | quote }}
      imagePullPolicy: {{ .Values.image.pullPolicy }}
      ports:
        - name: http
          containerPort: 3002
      env:
        {{- range list "POSTGRES_HOST" "POSTGRES_PORT" "POSTGRES_DB" "POSTGRES_USER" "PG_POOL_MAX" "REDIS_URL" "RESULTS_CACHE_SECONDS" "VOTE_TTL_SECONDS" }}
        - name: {{ . }}
          valueFrom:
            configMapKeyRef:
              name: {{ $cfg }}
              key: {{ . }}
        {{- end }}
        - name: POSTGRES_PASSWORD
          valueFrom:
            secretKeyRef:
              name: {{ $secret }}
              key: POSTGRES_PASSWORD
        - name: VOTE_SALT
          valueFrom:
            secretKeyRef:
              name: {{ $secret }}
              key: VOTE_SALT
        - name: DATABASE_URL
          value: postgres://$(POSTGRES_USER):$(POSTGRES_PASSWORD)@$(POSTGRES_HOST):$(POSTGRES_PORT)/$(POSTGRES_DB)
        - name: PORT
          value: "3002"
        - name: POD_NAME
          valueFrom:
            fieldRef:
              fieldPath: metadata.name
      resources:
        {{- toYaml .Values.voteApi.resources | nindent 8 }}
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
      lifecycle:
        preStop:
          sleep:
            seconds: 5
      securityContext:
        allowPrivilegeEscalation: false
        runAsNonRoot: true
        runAsUser: 1000
        runAsGroup: 1000
        capabilities:
          drop: ["ALL"]
{{- end }}
