<script setup lang="ts">
import { computed } from 'vue'
import { Mapper } from '../benchmarks/benchmarks'

const topHttp = computed(() => Mapper.instance.getBenchmarksForBackend()[0])
const topValidation = computed(() => Mapper.instance.getBenchmarksForValidation()[0])
const topReactivity = computed(() => Mapper.instance.getBenchmarksForReactivity()[0])
const httpCount = computed(() => Mapper.instance.getFrameworkPackages().length)
const validationCount = computed(() => Mapper.instance.validationBenchmarks?.packages?.length ?? 0)
const reactivityCount = computed(() => Mapper.instance.getReactivityPackages().length)
const dartVersion = computed(
  () => (Mapper.instance.validationBenchmarks?.dart ?? Mapper.instance.backendBenchmarks?.dart ?? 'Dart').split(' ')[0],
)
</script>

<template>
  <section class="dm-hero" aria-labelledby="home-title">
    <div class="dm-hero-copy">
      <p class="dm-eyebrow">BENCHMARKS FOR DART &amp; FLUTTER</p>
      <h1 id="home-title" class="dm-serif-title">
        Real numbers.<br /><em>Side by side.</em>
      </h1>
      <p class="dm-lead dm-hero-desc">
        Reproducible AOT benchmarks comparing Dart web frameworks and validation libraries, measuring throughput, tail latency, and memory consumption under real load.
      </p>
      <div class="dm-hero-actions">
        <a class="dm-btn-primary" href="/web/">
          Web Frameworks <span aria-hidden="true">↗</span>
        </a>
        <a class="dm-btn-secondary" href="/validation/">
          Validation Libraries <span aria-hidden="true">→</span>
        </a>
      </div>
      <div class="dm-hero-meta">
        <span><code>Dart {{ dartVersion }}</code></span>
        <span>{{ httpCount }} web frameworks · {{ validationCount }} validators · {{ reactivityCount }} state libraries · AOT compiled</span>
      </div>
    </div>

    <div class="dm-panel">
      <div class="dm-panel-bar">
        <span class="flex items-center gap-2">
          <span class="dm-status-dot" aria-hidden="true"></span>
          Latest AOT snapshot
        </span>
        <span>Dartmark</span>
      </div>
      <div class="dm-snapshot-body">
        <div v-if="topHttp" class="dm-snapshot-row">
          <div>
            <p class="dm-snapshot-kicker">01 / WEB FRAMEWORKS</p>
            <p class="dm-snapshot-name">{{ topHttp.framework }}</p>
            <p class="dm-snapshot-sub">
              Peak {{ topHttp.memoryUsedBytes ? (topHttp.memoryUsedBytes / (1024 * 1024)).toFixed(1) + ' MB' : 'N/A' }}
              · P99 {{ topHttp.p99.toFixed(2) }} ms
            </p>
          </div>
          <div class="dm-snapshot-metric">
            <strong>{{ Math.round(topHttp.rps).toLocaleString() }}</strong>
            <span>req/s</span>
          </div>
        </div>
        <div v-if="topValidation" class="dm-snapshot-row">
          <div>
            <p class="dm-snapshot-kicker">02 / VALIDATION</p>
            <p class="dm-snapshot-name">{{ topValidation.package }}</p>
            <p class="dm-snapshot-sub">
              Flat object · {{ topValidation.benchmarks[0]?.avgTime.toFixed(0) }} ns/iter
            </p>
          </div>
          <div class="dm-snapshot-metric">
            <strong>{{ Math.round(topValidation.benchmarks[0]?.avgScore ?? 0).toLocaleString() }}</strong>
            <span>ops/s</span>
          </div>
        </div>
        <div v-if="topReactivity" class="dm-snapshot-row">
          <div>
            <p class="dm-snapshot-kicker">03 / REACTIVITY</p>
            <p class="dm-snapshot-name">{{ topReactivity.package }}</p>
            <p class="dm-snapshot-sub">
              Diamond (100) · {{ (topReactivity.activeCase?.avgTime ?? 0).toFixed(0) }} ns/op
            </p>
          </div>
          <div class="dm-snapshot-metric">
            <strong>{{ Math.round(topReactivity.activeCase?.avgScore ?? 0).toLocaleString() }}</strong>
            <span>ops/s</span>
          </div>
        </div>
      </div>
      <div class="dm-panel-foot">
        <span aria-hidden="true">✓</span> Preflight verified before timing · Open source on GitHub
      </div>
    </div>
  </section>
</template>

<style scoped>
.dm-hero {
  display: grid;
  grid-template-columns: 1.05fr 0.95fr;
  align-items: center;
  gap: 56px;
  padding: 88px 0 72px;
}
.dm-hero-desc {
  max-width: 480px;
}
.dm-hero-actions {
  display: flex;
  flex-wrap: wrap;
  align-items: center;
  gap: 20px;
  margin-top: 28px;
}
.dm-hero-meta {
  display: flex;
  flex-wrap: wrap;
  align-items: center;
  gap: 12px;
  margin-top: 24px;
  font-size: 12px;
  color: var(--vp-c-text-3);
}
.dm-hero-meta code {
  padding: 4px 8px;
  border-radius: 5px;
  background: var(--vp-c-bg-alt);
  border: 1px solid var(--vp-c-divider);
  color: var(--vp-c-text-2);
  font-size: 12px;
}
.dm-snapshot-body {
  display: flex;
  flex-direction: column;
}
.dm-snapshot-row {
  display: flex;
  align-items: center;
  justify-content: space-between;
  gap: 16px;
  padding: 22px 24px;
  border-bottom: 1px solid var(--vp-c-divider);
}
.dm-snapshot-row:last-child {
  border-bottom: none;
}
.dm-snapshot-kicker {
  font-size: 10px;
  letter-spacing: 0.1em;
  color: var(--vp-c-text-3);
  margin: 0 0 6px;
}
.dm-snapshot-name {
  font-size: 18px;
  font-weight: 600;
  letter-spacing: -0.02em;
  color: var(--vp-c-text-1);
  margin: 0 0 4px;
}
.dm-snapshot-sub {
  font-size: 13px;
  color: var(--vp-c-text-2);
  margin: 0;
}
.dm-snapshot-metric {
  text-align: right;
  font-variant-numeric: tabular-nums;
}
.dm-snapshot-metric strong {
  display: block;
  font-size: 22px;
  font-weight: 600;
  color: var(--vp-c-brand-1);
  letter-spacing: -0.02em;
}
.dm-snapshot-metric span {
  font-size: 12px;
  color: var(--vp-c-text-3);
}
.dm-panel-foot {
  border-top: 1px solid var(--vp-c-divider);
  padding: 13px 20px;
  font-size: 12px;
  color: var(--vp-c-text-2);
  background: var(--vp-c-bg-soft);
}
.dm-panel-foot > span {
  color: var(--vp-c-brand-1);
  margin-right: 6px;
}
@media (max-width: 959px) {
  .dm-hero {
    gap: 32px;
    padding: 56px 0;
  }
}
@media (max-width: 767px) {
  .dm-hero {
    grid-template-columns: 1fr;
    padding: 40px 0;
  }
}
</style>
