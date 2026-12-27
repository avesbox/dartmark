<script setup lang="ts">
import { computed, ref } from 'vue'
import { Mapper } from '../benchmarks/benchmarks'

const benchmarks = ref(Mapper.instance.getBenchmarksForBackend() || [])
const totalPackages = computed(() => Mapper.instance.getFrameworkPackages().length)

const formatVsBaseline = (pct?: number | null) => {
  if (pct == null || !Number.isFinite(pct)) return 'N/A'
  return `${pct > 0 ? '+' : ''}${pct.toFixed(1)}%`
}

const specs = computed(() => {
  const http = Mapper.instance.backendBenchmarks
  const first = http?.results?.[0]
  return [
    { label: 'DATE', value: http?.date ? new Date(http.date).toLocaleDateString() : 'N/A' },
    { label: 'CPU', value: http?.cpu ?? first?.cpu ?? 'N/A' },
    { label: 'OS', value: http?.system ?? first?.system ?? 'N/A' },
    { label: 'DART', value: (http?.dart ?? 'N/A').split(' ')[0] },
    { label: 'TOOL', value: 'OHA 1.13.0' },
  ]
})
</script>

<template>
  <section class="dm-section" aria-labelledby="web-title">
    <div class="dm-section-head">
      <div>
        <p class="dm-eyebrow">01 / WEB FRAMEWORKS · {{ totalPackages }} PACKAGES</p>
        <h2 id="web-title" class="dm-section-title">HTTP throughput &amp; memory.</h2>
      </div>
      <p class="dm-lead dm-section-copy">
        Concurrent HTTP JSON echo benchmarks measuring requests per second, tail latency, CPU utilization, and peak RSS memory under load.
      </p>
    </div>

    <div class="dm-grid">
      <a
        v-for="(result, index) in benchmarks"
        :key="result.framework"
        :href="'/web/' + result.framework.toLowerCase()"
        class="dm-card"
      >
        <div class="dm-card-top">
          <span class="dm-rank" :class="{ 'is-top': index === 0 }">
            {{ String(index + 1).padStart(2, '0') }}
          </span>
          <span class="dm-version">v{{ result.version }}</span>
        </div>
        <h3 class="dm-card-title">
          {{ result.framework }}
          <span aria-hidden="true">↗</span>
        </h3>
        <div class="dm-metrics">
          <div class="dm-metric-row">
            <span>RPS</span>
            <strong>{{ Math.round(result.rps).toLocaleString() }} req/s</strong>
          </div>
          <div v-if="result.vsBaselinePct != null" class="dm-metric-row">
            <span>vs dart:io</span>
            <strong :class="result.vsBaselinePct >= 0 ? 'is-gain' : 'is-loss'">
              {{ formatVsBaseline(result.vsBaselinePct) }}
            </strong>
          </div>
          <div class="dm-metric-row">
            <span>Peak Memory</span>
            <strong>{{ result.memoryUsedBytes ? (result.memoryUsedBytes / (1024 * 1024)).toFixed(1) + ' MB' : 'N/A' }}</strong>
          </div>
          <div class="dm-bar-track">
            <div class="dm-bar-fill" :style="{ width: result.rpsPercentage + '%' }"></div>
          </div>
        </div>
      </a>
    </div>

    <div class="dm-section-foot">
      <a href="/web/" class="dm-btn-secondary">
        All web benchmarks <span aria-hidden="true">→</span>
      </a>
      <div class="dm-specs">
        <span v-for="spec in specs" :key="spec.label">
          <strong>{{ spec.label }}</strong>{{ spec.value }}
        </span>
      </div>
    </div>
  </section>
</template>

<style scoped>
.dm-section-head {
  display: grid;
  grid-template-columns: 1fr 1fr;
  align-items: end;
  gap: 32px;
  margin-bottom: 32px;
}
.dm-section-copy {
  font-size: 15px;
}
.dm-grid {
  display: grid;
  grid-template-columns: repeat(3, minmax(0, 1fr));
  gap: 16px;
}
.dm-card-top {
  display: flex;
  justify-content: space-between;
  align-items: center;
  margin-bottom: 14px;
  font-size: 11px;
  font-family: ui-monospace, SFMono-Regular, Menlo, Monaco, Consolas, monospace;
}
.dm-rank {
  color: var(--vp-c-text-3);
  letter-spacing: 0.08em;
}
.dm-rank.is-top {
  color: var(--vp-c-brand-1);
  font-weight: 700;
}
.dm-version {
  color: var(--vp-c-text-3);
}
.dm-card-title {
  display: flex;
  justify-content: space-between;
  align-items: center;
  font-size: 19px;
  font-weight: 600;
  letter-spacing: -0.025em;
  color: var(--vp-c-text-1);
  margin: 0 0 18px;
}
.dm-card-title span {
  color: var(--vp-c-brand-1);
  font-size: 16px;
}
.dm-metrics {
  display: flex;
  flex-direction: column;
  gap: 8px;
}
.dm-metric-row {
  display: flex;
  justify-content: space-between;
  font-size: 13px;
  color: var(--vp-c-text-2);
  font-variant-numeric: tabular-nums;
}
.dm-metric-row strong {
  color: var(--vp-c-text-1);
  font-weight: 600;
}
.dm-metric-row strong.is-gain {
  color: var(--vp-c-green-1, #16a34a);
}
.dm-metric-row strong.is-loss {
  color: var(--vp-c-text-2);
}
.dm-bar-track {
  width: 100%;
  height: 5px;
  border-radius: 999px;
  background: var(--vp-c-bg-alt);
  overflow: hidden;
  margin-top: 6px;
}
.dm-bar-fill {
  height: 100%;
  border-radius: 999px;
  background: var(--vp-c-brand-1);
}
.dm-section-foot {
  margin-top: 24px;
  display: flex;
  flex-wrap: wrap;
  justify-content: space-between;
  align-items: center;
  gap: 12px 24px;
}
.dm-section-foot .dm-specs {
  margin-top: 0;
}
@media (max-width: 959px) {
  .dm-grid {
    grid-template-columns: repeat(2, minmax(0, 1fr));
  }
}
@media (max-width: 767px) {
  .dm-section-head,
  .dm-grid {
    grid-template-columns: 1fr;
  }
}
</style>
