{{- define "devopspro.fullname" -}}
{{- printf "%s" .Release.Name | trunc 63 | trimSuffix "-" -}}
{{- end -}}

{{/* Name shared by stable and canary releases (Service, SA, HPA...). */}}
{{- define "devopspro.baseName" -}}
{{- default .Release.Name .Values.canary.stableReleaseName | trunc 63 | trimSuffix "-" -}}
{{- end -}}

{{- define "devopspro.track" -}}
{{- if .Values.canary.enabled }}canary{{ else }}stable{{ end -}}
{{- end -}}

{{/* Service selector: matches stable AND canary pods so the canary takes real traffic. */}}
{{- define "devopspro.selectorLabels" -}}
app.kubernetes.io/name: {{ .Chart.Name }}
app.kubernetes.io/instance: {{ include "devopspro.baseName" . }}
{{- end -}}

{{/* Deployment selector: unique per track so stable and canary Deployments never adopt each other's pods. */}}
{{- define "devopspro.podSelectorLabels" -}}
{{ include "devopspro.selectorLabels" . }}
track: {{ include "devopspro.track" . }}
{{- end -}}

{{- define "devopspro.labels" -}}
{{ include "devopspro.selectorLabels" . }}
helm.sh/chart: {{ .Chart.Name }}-{{ .Chart.Version }}
app.kubernetes.io/version: {{ .Values.image.tag | default .Chart.AppVersion | quote }}
app.kubernetes.io/managed-by: {{ .Release.Service }}
app.kubernetes.io/part-of: devopspro
{{- end -}}

{{- define "devopspro.image" -}}
{{- if .Values.image.digest -}}
{{ .Values.image.repository }}@{{ .Values.image.digest }}
{{- else -}}
{{ .Values.image.repository }}:{{ .Values.image.tag | default .Chart.AppVersion }}
{{- end -}}
{{- end -}}
