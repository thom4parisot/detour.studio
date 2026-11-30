---
title: "Weeknotes #{{ .Name | title }}"
date: {{ now.Format "2006-01-02" }}
author: thomas
written_in: Crest
images: [/weeknotes/images/{{ now.Format "2006" }}/{{ now.Format "1" }}/x.webp]
network:
{{- /* Collecte de `bin/weeknote` : traces publiques seulement (jamais d'email ni d'agenda). */}}
{{- $collecte := printf "_collecte/%s.json" .File.ContentBaseName }}
{{- $traces := slice }}
{{- if os.FileExists $collecte }}{{ with (os.ReadFile $collecte | transform.Unmarshal).traces }}{{ $traces = . }}{{ end }}{{ end }}
{{- $keywords := slice }}
{{- range $traces }}{{ with .keyword }}{{ $keywords = $keywords | append . }}{{ end }}{{ end }}
keywords:
{{- with $keywords | uniq }}{{ range . }}
- {{ . }}{{ end }}{{ else }}
- Solstice SI
- Stylo{{ end }}
---


<!--more-->

## Ce qui s'est passé
{{- with $traces }}
{{- $autres := slice }}
{{- range . }}{{ if not (in (slice "détour.studio" "Hyper/liens") .projet) }}{{ $autres = $autres | append .projet }}{{ end }}{{ end }}
{{- range slice "détour.studio" | append ($autres | uniq | sort) }}
{{- $projet := . }}
{{- $lignes := slice }}
{{- $commits := slice }}
{{- range where $traces "projet" $projet }}{{ if eq .type "commit" }}{{ $commits = $commits | append .titre }}{{ else }}{{ $lignes = $lignes | append .titre }}{{ end }}{{ end }}
{{- if not $lignes }}{{ $lignes = first 10 ($commits | uniq) }}{{ end }}

{{ $projet }}
{{- range $lignes | uniq }}
: {{ . }}{{ else }}
: x{{ end }}
{{- end }}
{{- else }}

détour.studio
: x

Solstice
: x

Stylo
: x

Stocks fédérés de vélo
: x
{{- end }}


![](/weeknotes/images/{{ now.Format "2006" }}/{{ now.Format "1" }}/x.webp " ({{ now | time.Format ":date_long" }})")


## Hyper/liens

{{ range where $traces "projet" "Hyper/liens" -}}
{{ if .coeur }}- <span aria-label="J'ai beaucoup aimé">❤️❤️</span>{{ else }}- <span aria-label="J'ai aimé">❤️</span>{{ end }} [{{ .titre }}]({{ .url }})
{{ end -}}
- <span aria-label="J'ai beaucoup aimé">❤️❤️</span> []().
- <span aria-label="J'ai aimé">❤️</span> []()
- <span aria-label="J'ai eu de la peine avec">💔</span> []()
