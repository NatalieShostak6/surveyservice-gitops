{{/*
Шаблон пода frontend (spec.template). Спільний для Deployment
(frontend-deployment.yaml) і Rollout (rollout.yaml).
Виклик: include "surveyservice.frontend.podTemplate" . | nindent 4
*/}}
{{- define "surveyservice.frontend.podTemplate" -}}
metadata:
  labels:
    {{- include "surveyservice.labels" . | nindent 4 }}
    app.kubernetes.io/component: frontend
  annotations:
    {{- /* subPath-монтування не оновлюється на льоту — новий конфіг nginx потрапляє в под лише через rollout */}}
    checksum/config: {{ include (print $.Template.BasePath "/configmap.yaml") . | sha256sum }}
spec:
  containers:
    - name: frontend
      image: {{ include "surveyservice.appImage" (dict "root" . "repository" .Values.frontend.image.repository) | quote }}
      imagePullPolicy: {{ .Values.image.pullPolicy }}
      ports:
        - name: http
          containerPort: 80
      volumeMounts:
        - name: nginx-conf
          mountPath: /etc/nginx/conf.d/default.conf
          subPath: nginx.conf
          readOnly: true
      resources:
        {{- toYaml .Values.frontend.resources | nindent 8 }}
      {{- /* /healthz віддає сам nginx, без бекендів: падіння API не перезапускає живий інтерфейс */}}
      livenessProbe:
        httpGet:
          path: /healthz
          port: http
        initialDelaySeconds: 5
        periodSeconds: 15
        timeoutSeconds: 3
        failureThreshold: 3
      readinessProbe:
        httpGet:
          path: /healthz
          port: http
        initialDelaySeconds: 2
        periodSeconds: 5
        timeoutSeconds: 3
        failureThreshold: 3
      lifecycle:
        preStop:
          sleep:
            seconds: 5
      {{- /* runAsNonRoot не вказано: головний процес nginx в офіційному образі стартує під root */}}
      securityContext:
        allowPrivilegeEscalation: false
  volumes:
    - name: nginx-conf
      configMap:
        name: {{ include "surveyservice.configMapName" . }}
        items:
          - key: nginx.conf
            path: nginx.conf
{{- end }}
