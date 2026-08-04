{{/*
Base name for the release.
*/}}
{{- define "gardenia.fullname" -}}
{{- .Release.Name -}}
{{- end -}}

{{/*
Common labels applied to every resource.
*/}}
{{- define "gardenia.labels" -}}
app.kubernetes.io/part-of: gardenia
app.kubernetes.io/managed-by: {{ .Release.Service }}
app.kubernetes.io/instance: {{ .Release.Name }}
environment: {{ .Values.environment }}
{{- end -}}

{{/*
Selector labels for a given component (api|web|rustfs). Pass (dict "root" . "component" "api").
*/}}
{{- define "gardenia.selectorLabels" -}}
app.kubernetes.io/name: {{ printf "%s-%s" .root.Release.Name .component }}
app.kubernetes.io/component: {{ .component }}
{{- end -}}

{{/*
CloudNativePG cluster name (kept short and predictable so the -rw/-ro/-r services are easy to reference).
*/}}
{{- define "gardenia.postgres.clusterName" -}}
{{- printf "%s-postgres" .Release.Name -}}
{{- end -}}

{{/*
CloudNativePG auto-generates "<cluster-name>-app" with username/password/host/port/dbname/uri keys.
*/}}
{{- define "gardenia.postgres.appSecretName" -}}
{{- printf "%s-app" (include "gardenia.postgres.clusterName" .) -}}
{{- end -}}

{{- define "gardenia.postgres.rwServiceName" -}}
{{- printf "%s-rw" (include "gardenia.postgres.clusterName" .) -}}
{{- end -}}

{{- define "gardenia.rustfs.serviceName" -}}
{{- printf "%s-rustfs" .Release.Name -}}
{{- end -}}

{{- define "gardenia.api.serviceName" -}}
{{- printf "%s-api" .Release.Name -}}
{{- end -}}

{{- define "gardenia.web.serviceName" -}}
{{- printf "%s-web" .Release.Name -}}
{{- end -}}
