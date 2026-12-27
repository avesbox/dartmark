<script setup lang="ts">
import { computed, onMounted, ref } from 'vue'
import Table, { Column } from '../table.vue'
import StatCard, { StatItem } from '../stat-card.vue'
import { Mapper, ReactivityPackage } from '../benchmarks/benchmarks'
import { useData } from 'vitepress'

const props = defineProps<{
  pkg?: string
}>()

const { params } = useData()

const caseLabels: Record<string, string> = {
  single_update: 'Single Update',
  fan_out_100: 'Fan-Out (100)',
  deep_chain_50: 'Deep Chain (50)',
  diamond_100: 'Diamond (100)',
  wide_sparse_1000: 'Wide Sparse (1,000)',
  batch_update: 'Batch Update (10)',
  create_dispose_1000: 'Create & Dispose (1k)',
}

const columns: Column[] = [
  { key: 'scenario', label: 'Scenario' },
  { key: 'score', label: 'SCORE', align: 'right' },
  { key: 'vsBaseline', label: 'VS DART_NATIVE', align: 'right' },
  { key: 'avgTime', label: 'AVG TIME', align: 'right' },
  { key: 'p99Time', label: 'P99', align: 'right' },
  { key: 'glitchFree', label: 'GLITCH-FREE', align: 'center' },
]

const pkg = ref<ReactivityPackage | undefined>(undefined)
const rows = ref<Record<string, any>[]>([])
const footprintStats = ref<StatItem[]>([])

const baselineId = computed(() => Mapper.instance.getReactivityBaselineId())
const isBaselinePkg = computed(() =>
  Boolean(pkg.value && (pkg.value.baseline || Mapper.instance.isReactivityBaseline(pkg.value.name))),
)

const links = computed(() =>
  [
    { label: pkg.value?.publisher, href: pkg.value?.publisherUrl },
    { label: 'pub.dev', href: pkg.value?.name && !isBaselinePkg.value ? 'https://pub.dev/packages/' + pkg.value.name : '' },
    { label: 'Repository', href: pkg.value?.repository },
    { label: 'Homepage', href: pkg.value?.homepage },
  ].filter((item) => item.label && item.href),
)

const formatMb = (bytes?: number) => (bytes && bytes > 0 ? (bytes / (1024 * 1024)).toFixed(2) : 'N/A')

onMounted(() => {
  const results = Mapper.instance.reactivityBenchmarks?.results || []
  const target = props?.pkg ?? params.value?.pkg
  pkg.value = Mapper.instance.reactivityBenchmarks?.packages.find((p) => p.name === target)
  const rec = results.find((v) => v.package === target)
  if (!rec) return

  footprintStats.value = [
    { key: 'paradigm', label: 'Paradigm', value: (rec.paradigm ?? 'signals').toUpperCase(), unit: '' },
    {
      key: 'memory',
      label: 'Peak Memory',
      value: formatMb(rec.memoryUsedBytes),
      unit: rec.memoryUsedBytes ? 'MB' : '',
    },
    {
      key: 'size',
      label: 'AOT Binary Size',
      value: formatMb(rec.size),
      unit: rec.size ? 'MB' : '',
    },
  ]

  rows.value = rec.benchmarks.map((b) => {
    const pct = Mapper.instance.computeReactivityVsBaselinePct(rec, b.name)
    return {
      scenario: caseLabels[b.name] ?? b.name,
      score: Math.round(b.avgScore).toLocaleString(),
      vsBaseline: pct == null ? 'N/A' : `${pct > 0 ? '+' : ''}${pct.toFixed(1)}%`,
      vsBaselineNum: pct,
      avgTime: b.avgTime.toFixed(1),
      p99Time: b.p99Time.toFixed(1),
      glitchFree: b.glitchFree !== false,
      warningMessage: b.warningMessage ?? null,
    }
  })
})
</script>

<template>
  <section class="dm-shell dm-page-head">
    <div class="dm-head-grid">
      <div>
        <p class="dm-eyebrow">
          {{ isBaselinePkg ? 'REFERENCE BASELINE' : 'REACTIVITY &amp; STATE' }} · v{{ pkg?.version ?? 'unknown' }}
        </p>
        <h1 class="dm-serif-title">{{ pkg?.name }}</h1>
      </div>
      <p class="dm-lead">{{ pkg?.description }}</p>
    </div>

    <div class="dm-links">
      <a
        v-if="pkg?.name && !isBaselinePkg && baselineId"
        :href="'/reactivity/?a=' + encodeURIComponent(pkg.name) + '&b=' + encodeURIComponent(baselineId)"
        class="dm-pill"
      >
        ⇄ Compare vs {{ baselineId }}
      </a>
      <a
        v-if="pkg?.name"
        :href="'/reactivity/?compare=' + encodeURIComponent(pkg.name)"
        class="dm-pill"
      >
        ⇄ Compare with another library
      </a>
      <a
        v-for="link in links"
        :key="link.label"
        :href="link.href"
        target="_blank"
        rel="noopener noreferrer"
        class="dm-pill"
      >
        {{ link.label }} <span aria-hidden="true">↗</span>
      </a>
    </div>

    <div v-if="footprintStats.length" class="dm-stats-grid">
      <StatCard
        v-for="stat in footprintStats"
        :key="stat.key"
        :label="stat.label"
        :value="stat.value"
        :unit="stat.unit"
      />
    </div>

    <Table :columns="columns" :records="rows">
      <template #cell-score="{ value }">
        {{ value }} <span class="dm-unit">ops/s</span>
      </template>
      <template #cell-vsBaseline="{ record, value }">
        <span
          class="dm-delta-cell"
          :class="typeof record.vsBaselineNum === 'number' ? (record.vsBaselineNum >= 0 ? 'is-gain' : 'is-loss') : ''"
        >
          {{ value }}
        </span>
      </template>
      <template #cell-avgTime="{ value }">
        {{ value }} <span class="dm-unit">ns/op</span>
      </template>
      <template #cell-p99Time="{ value }">
        {{ value }} <span class="dm-unit">ns</span>
      </template>
      <template #cell-glitchFree="{ record }">
        <span class="dm-glitch-cell">
          <span v-if="record.glitchFree" class="is-ok">✓</span>
          <span v-else-if="record.warningMessage" class="dm-warn" :title="record.warningMessage" aria-label="Warning">⚠</span>
          <span v-else>—</span>
        </span>
      </template>
    </Table>
  </section>
</template>

<style scoped>
.dm-head-grid {
  display: grid;
  grid-template-columns: 1fr 1fr;
  align-items: end;
  gap: 32px;
  margin-bottom: 24px;
}
.dm-links {
  display: flex;
  flex-wrap: wrap;
  gap: 10px;
  margin-bottom: 28px;
}
.dm-stats-grid {
  display: grid;
  grid-template-columns: repeat(3, minmax(0, 1fr));
  gap: 14px;
  margin-bottom: 28px;
}
.dm-unit {
  font-size: 11px;
  color: var(--vp-c-text-3);
}
.dm-delta-cell {
  font-weight: 600;
}
.dm-delta-cell.is-gain {
  color: var(--vp-c-green-1, #16a34a);
}
.dm-delta-cell.is-loss {
  color: var(--vp-c-text-2);
}
.dm-glitch-cell {
  display: inline-flex;
  align-items: center;
  justify-content: center;
}
.is-ok {
  color: var(--vp-c-green-1, #16a34a);
  font-weight: 700;
}
.dm-warn {
  color: var(--vp-c-yellow-1, #d97706);
  cursor: help;
  font-size: 13px;
}
@media (max-width: 767px) {
  .dm-head-grid,
  .dm-stats-grid {
    grid-template-columns: 1fr;
  }
}
</style>
