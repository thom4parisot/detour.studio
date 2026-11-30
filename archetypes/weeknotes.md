---
title: "Weeknotes #{{ .Name | title }}"
date: {{ now.Format "2006-01-02" }}
author: thomas
written_in: Crest
images: [/weeknotes/images/{{ now.Format "2006" }}/{{ now.Format "1" }}/x.webp]
network:
{{- /* Collecte de `bin/weeknote` : noms des projets actifs, keywords et traces publiques (jamais d'email ni d'agenda). */}}
{{- $collecte := printf "_collecte/%s.json" .File.ContentBaseName }}
{{- $c := dict }}
{{- if os.FileExists $collecte }}{{ $c = os.ReadFile $collecte | transform.Unmarshal }}{{ end }}
{{- $traces := $c.traces | default slice }}
keywords:
{{- with $c.keywords }}{{ range . }}
- {{ . }}{{ end }}{{ else }}
- Solstice SI
- Stylo{{ end }}
---


<!--more-->

## Ce qui s'est passé
{{- with $c.projets }}
{{- range . }}

{{ . }}
: x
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
