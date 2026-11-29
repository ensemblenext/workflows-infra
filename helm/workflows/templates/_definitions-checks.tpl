{{/*
  Refuse a git-definitions configuration that cannot work.

  Both of these fail at `helm template` time rather than at runtime, because both
  produce a deployment that comes up healthy and then loses or corrupts data --
  the kind of thing nobody notices until somebody cannot find a change they made.
*/}}
{{- define "workflows.validateDefinitions" -}}
{{- $server := .Values.server -}}
{{- $config := $server.config | default dict -}}
{{- if eq (toString (index $config "GIT_DEFINITIONS_ENABLED")) "true" -}}

  {{- if not $server.definitionsPersistence.enabled -}}
    {{- fail "GIT_DEFINITIONS_ENABLED is true but server.definitionsPersistence.enabled is false. GIT_DEFINITIONS_ROOT holds the clones and, unless GIT_DEFINITIONS_ORIGIN points elsewhere, the origin itself -- on an emptyDir the first pod restart loses every definition. Enable it, or set GIT_DEFINITIONS_ENABLED to false." -}}
  {{- end -}}

  {{/*
    One writer. The clone directory is a git working tree, and the code that writes
    it serialises git commands with a lock that is in-process: its premise is that a
    clone belongs to exactly one process. Several replicas break that premise, and
    the access mode decides how. ReadWriteOnce cannot attach to two nodes, so the
    second replica simply never starts; ReadWriteMany lets them all in and they
    interleave index updates into commits containing half of each change, which is
    worse because it looks like it works.
  */}}
  {{/*
    The volume and the root have to be the same place. They are two values an
    operator sets separately, and when they disagree nothing complains: the volume
    mounts where nobody writes, the clones land on the pod's own filesystem, and it
    behaves perfectly until the first restart takes every definition with it.
  */}}
  {{- $root := index $config "GIT_DEFINITIONS_ROOT" | default "" -}}
  {{- $mount := $server.definitionsPersistence.mountPath -}}
  {{- if not $root -}}
    {{- fail (printf "GIT_DEFINITIONS_ENABLED is true but GIT_DEFINITIONS_ROOT is not set. Set server.config.GIT_DEFINITIONS_ROOT to %s, which is where the persistent volume is mounted." $mount) -}}
  {{- else if not (hasPrefix $mount $root) -}}
    {{- fail (printf "GIT_DEFINITIONS_ROOT is %s but the persistent volume is mounted at %s. The clones would be written to the pod's own filesystem and lost on the first restart. Make them agree." $root $mount) -}}
  {{- end -}}

  {{- $replicas := int ($server.replicaCount | default 1) -}}
  {{- if $server.autoscaling.enabled -}}
    {{- fail "GIT_DEFINITIONS_ENABLED is true but server.autoscaling.enabled is true. The definition clones are git working trees guarded by an in-process lock, so they take exactly one writer: set server.autoscaling.enabled=false and server.replicaCount=1. Serving definitions from several replicas needs the shared-origin design, which does not exist yet." -}}
  {{- else if gt $replicas 1 -}}
    {{- fail (printf "GIT_DEFINITIONS_ENABLED is true but server.replicaCount is %d. The definition clones take exactly one writer; set server.replicaCount=1." $replicas) -}}
  {{- end -}}

{{- end -}}
{{- end -}}
