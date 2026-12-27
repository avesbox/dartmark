<script setup lang="ts">
import { computed, onBeforeUnmount, onMounted, ref, watch } from 'vue'
import Table, { Column } from '../table.vue'
import ComparePanel, { CompareGroup, ComparePackageOption } from '../compare-panel.vue'
import { Mapper } from '../benchmarks/benchmarks'

const caseLabels: Record<string, string> = {
  single_update: 'Single Update',
  fan_out_100: 'Fan-Out (100)',
  deep_chain_50: 'Deep Chain (50)',
  diamond_100: 'Diamond (100)',
  wide_sparse_1000: 'Wide Sparse (1,000)',
  batch_update: 'Batch Update (10)',
  create_dispose_1000: 'Create & Dispose (1k)',
}

const caseDescriptions: Record<string, string> = {
  single_update: '1 source → 1 derived (x * 2 + 1) → 1 subscriber. Measures per-update dispatch floor.',
  fan_out_100: '1 source observed by 100 independent subscribers. Measures listener iteration overhead.',
  deep_chain_50: '50-level linear derived chain (s → c1 → … → c50 → subscriber). Measures propagation depth cost.',
  diamond_100: '1 source → 100 derived branches → 1 aggregator → 1 subscriber. Tests glitch-free convergence.',
  wide_sparse_1000: '1,000 sources with 100 selectors reading 3 sources each; mutates 1 source per step.',
  batch_update: 'Mutates 10 sources in one batch feeding 1 combined derived subscriber. Tests update coalescing.',
  create_dispose_1000: 'Allocates 1,000 sources, 1,000 derived nodes, and 1,000 subscriptions, reads once, and disposes all.',
}

const myColumns: Column[] = [
  { key: 'name', label: 'Package' },
  { key: 'operations', label: 'SCORE', align: 'right', sortable: true, sortDirection: 'desc' },
  { key: 'vsBaselinePct', label: 'VS DART_NATIVE', align: 'right', sortable: true, sortDirection: 'desc' },
  { key: 'time', label: 'TIME', align: 'right', sortable: true, sortDirection: 'asc' },
  { key: 'p99', label: 'P99', align: 'right', sortable: true, sortDirection: 'asc' },
  { key: 'memory', label: 'PEAK MEM', align: 'right', sortable: true, sortDirection: 'asc' },
  { key: 'size', label: 'BINARY', align: 'right', sortable: true, sortDirection: 'asc' },
]

const selectedCase = ref<string>('diamond_100')
const caseDropdownOpen = ref(false)
const viewMode = ref<'leaderboard' | 'compare'>('leaderboard')
const compareLeft = ref('')
const compareRight = ref('')
const caseDropdownRef = ref<HTMLElement | null>(null)

const baselineId = computed(() => Mapper.instance.getReactivityBaselineId())

const availableCases = computed<string[]>(() => {
  const first = Mapper.instance.reactivityBenchmarks?.results?.[0]
  return first ? first.benchmarks.map((b) => b.name) : Object.keys(caseLabels)
})

const formatMb = (bytes?: number) => (bytes && bytes > 0 ? Number((bytes / (1024 * 1024)).toFixed(2)) : null)

const baselineEntry = computed(() => {
  const base = Mapper.instance.getReactivityBaselineResult()
  if (!base) return null
  const bench = base.benchmarks.find((b) => b.name === selectedCase.value)
  if (!bench) return null
  return {
    name: base.package,
    nameUrl: '/reactivity/' + base.package,
    operations: Math.round(bench.avgScore),
    time: Number(bench.avgTime.toFixed(1)),
    p99: Number(bench.p99Time.toFixed(1)),
    memory: formatMb(base.memoryUsedBytes),
  }
})

const data = computed(() => {
  const records = Mapper.instance.reactivityBenchmarks?.results || []
  return records
    .filter((r) => !r.isBaseline && !Mapper.instance.isReactivityBaseline(r.package))
    .map((record) => {
      const bench =
        record.benchmarks.find((b) => b.name === selectedCase.value) ?? record.benchmarks[0]
      if (!bench) return null
      return {
        name: record.package,
        nameUrl: '/reactivity/' + record.package,
        paradigm: record.paradigm ?? '',
        operations: Number(bench.avgScore.toFixed(2)),
        vsBaselinePct: Mapper.instance.computeReactivityVsBaselinePct(record, bench.name),
        time: Number(bench.avgTime.toFixed(1)),
        p99: Number(bench.p99Time.toFixed(1)),
        memory: formatMb(record.memoryUsedBytes),
        size: formatMb(record.size),
        warningMessage: bench.warningMessage ?? null,
      }
    })
    .filter((row): row is NonNullable<typeof row> => row !== null)
})

const comparePackages = computed<ComparePackageOption[]>(() =>
  [...(Mapper.instance.reactivityBenchmarks?.results || [])]
    .sort((a, b) => {
      const aBase = a.isBaseline || Mapper.instance.isReactivityBaseline(a.package)
      const bBase = b.isBaseline || Mapper.instance.isReactivityBaseline(b.package)
      if (aBase !== bBase) return aBase ? 1 : -1
      const aScore = a.benchmarks.find((x) => x.name === selectedCase.value)?.avgScore ?? 0
      const bScore = b.benchmarks.find((x) => x.name === selectedCase.value)?.avgScore ?? 0
      return bScore - aScore
    })
    .map((r) => {
      const isBase = r.isBaseline || Mapper.instance.isReactivityBaseline(r.package)
      return {
        id: r.package,
        version: isBase ? 'baseline' : `v${r.version}`,
        href: '/reactivity/' + r.package,
      }
    }),
)

const compareGroups = computed<CompareGroup[]>(() => {
  const results = Mapper.instance.reactivityBenchmarks?.results || []
  const leftPkg = results.find((r) => r.package === compareLeft.value)
  const rightPkg = results.find((r) => r.package === compareRight.value)

  const buildMetric = (benchCase: string) => {
    const lb = leftPkg?.benchmarks.find((b) => b.name === benchCase)
    const rb = rightPkg?.benchmarks.find((b) => b.name === benchCase)
    return {
      key: benchCase,
      label: caseLabels[benchCase] ?? benchCase,
      unit: 'ops/s',
      leftValue: lb ? Math.round(lb.avgScore) : null,
      rightValue: rb ? Math.round(rb.avgScore) : null,
      leftSub: lb ? `${lb.avgTime.toFixed(0)} ns/op` : undefined,
      rightSub: rb ? `${rb.avgTime.toFixed(0)} ns/op` : undefined,
      higherIsBetter: true,
    }
  }

  return [
    {
      title: 'Reactive Workloads',
      metrics: availableCases.value.map(buildMetric),
    },
    {
      title: 'Memory & Binary Footprint',
      metrics: [
        {
          key: 'memory',
          label: 'Peak Memory (RSS)',
          unit: 'MB',
          leftValue: formatMb(leftPkg?.memoryUsedBytes),
          rightValue: formatMb(rightPkg?.memoryUsedBytes),
          higherIsBetter: false,
        },
        {
          key: 'size',
          label: 'AOT Binary Size',
          unit: 'MB',
          leftValue: formatMb(leftPkg?.size),
          rightValue: formatMb(rightPkg?.size),
          higherIsBetter: false,
        },
      ],
    },
  ]
})

const openCompareFor = (pkgName: string, opponent?: string) => {
  const ids = comparePackages.value.map((p) => p.id)
  compareLeft.value = pkgName
  if (opponent && ids.includes(opponent) && opponent !== pkgName) {
    compareRight.value = opponent
  } else if (!compareRight.value || compareRight.value === pkgName) {
    compareRight.value = ids.find((id) => id !== pkgName) ?? pkgName
  }
  viewMode.value = 'compare'
}

const formatDeltaPct = (val: unknown) => {
  if (typeof val !== 'number' || !Number.isFinite(val)) return 'N/A'
  return `${val > 0 ? '+' : ''}${val.toFixed(1)}%`
}

const syncUrl = () => {
  if (typeof window === 'undefined') return
  const url = new URL(window.location.href)
  if (viewMode.value === 'compare' && compareLeft.value && compareRight.value) {
    url.searchParams.delete('compare')
    url.searchParams.set('a', compareLeft.value)
    url.searchParams.set('b', compareRight.value)
  } else {
    url.searchParams.delete('compare')
    url.searchParams.delete('a')
    url.searchParams.delete('b')
  }
  window.history.replaceState({}, '', url.toString())
}

watch([viewMode, compareLeft, compareRight], syncUrl)

const handleClickOutside = (event: MouseEvent) => {
  if (caseDropdownRef.value && !caseDropdownRef.value.contains(event.target as Node)) {
    caseDropdownOpen.value = false
  }
}

const specs = computed(() => {
  const react = Mapper.instance.reactivityBenchmarks
  return [
    { label: 'DATE', value: react?.date ? new Date(react.date).toLocaleDateString() : 'N/A' },
    { label: 'CPU', value: react?.cpu || 'N/A' },
    { label: 'MEMORY', value: react?.memory || 'N/A' },
    { label: 'OS', value: react?.system || 'N/A' },
    { label: 'DART', value: (react?.dart ?? 'N/A').split(' ')[0] },
  ]
})

onMounted(() => {
  document.addEventListener('click', handleClickOutside)
  const ids = comparePackages.value.map((p) => p.id)
  const params = new URLSearchParams(window.location.search)
  const reqA = params.get('compare') ?? params.get('a')
  const reqB = params.get('b')
  compareLeft.value = reqA && ids.includes(reqA) ? reqA : (ids[0] ?? '')
  compareRight.value =
    reqB && ids.includes(reqB) && reqB !== compareLeft.value
      ? reqB
      : (ids.find((id) => id !== compareLeft.value) ?? compareLeft.value)
  if (reqA || reqB) {
    viewMode.value = 'compare'
  }
})

onBeforeUnmount(() => {
  document.removeEventListener('click', handleClickOutside)
})
</script>

<template>
  <section class="dm-shell dm-page-head">
    <div class="dm-head-grid">
      <div>
        <p class="dm-eyebrow">REACTIVITY &amp; STATE BENCHMARKS</p>
        <h1 class="dm-serif-title">State Management</h1>
      </div>
      <p class="dm-lead">
        {{ caseDescriptions[selectedCase] || 'Pure-Dart AOT reactivity benchmarks comparing signals, containers, notifiers, and streams.' }}
      </p>
    </div>

    <div class="dm-toolbar">
      <div class="dm-segmented" role="tablist" aria-label="View mode">
        <button
          type="button"
          role="tab"
          :aria-selected="viewMode === 'leaderboard'"
          class="dm-seg-btn"
          :class="{ 'is-active': viewMode === 'leaderboard' }"
          @click="viewMode = 'leaderboard'"
        >
          Leaderboard
        </button>
        <button
          v-if="comparePackages.length >= 2"
          type="button"
          role="tab"
          :aria-selected="viewMode === 'compare'"
          class="dm-seg-btn"
          :class="{ 'is-active': viewMode === 'compare' }"
          @click="viewMode = 'compare'"
        >
          ⇄ Compare
        </button>
      </div>

      <div v-if="viewMode === 'leaderboard'" class="dm-toolbar-right">
        <div ref="caseDropdownRef" class="relative">
          <button @click="caseDropdownOpen = !caseDropdownOpen" class="dm-control-btn">
            Scenario: {{ caseLabels[selectedCase] ?? selectedCase }}
            <span aria-hidden="true">{{ caseDropdownOpen ? '▴' : '▾' }}</span>
          </button>
          <div v-if="caseDropdownOpen" class="dm-dropdown">
            <button
              v-for="c in availableCases"
              :key="c"
              type="button"
              class="dm-dropdown-item"
              @click="selectedCase = c; caseDropdownOpen = false"
            >
              <span>{{ caseLabels[c] ?? c }}</span>
              <span v-if="selectedCase === c" class="dm-check">✓</span>
            </button>
          </div>
        </div>
      </div>
    </div>

    <div v-if="viewMode === 'leaderboard' && baselineEntry" class="dm-baseline-bar">
      <div class="dm-baseline-left">
        <span class="dm-baseline-badge">BASELINE</span>
        <a :href="baselineEntry.nameUrl" class="dm-pkg-link">{{ baselineEntry.name }}</a>
        <span class="dm-baseline-note">Reference floor (excluded from rankings)</span>
      </div>
      <div class="dm-baseline-metrics">
        <span><strong>{{ baselineEntry.operations.toLocaleString() }}</strong> <span class="dm-unit">ops/s</span></span>
        <span><strong>{{ baselineEntry.time }}</strong> <span class="dm-unit">ns/op</span></span>
        <span><strong>{{ baselineEntry.p99 }}</strong> <span class="dm-unit">ns p99</span></span>
        <span v-if="baselineEntry.memory != null"><strong>{{ baselineEntry.memory }}</strong> <span class="dm-unit">MB</span></span>
        <button
          v-if="data.length > 0 && baselineId"
          type="button"
          class="dm-row-cmp"
          @click="openCompareFor(data[0].name, baselineId)"
        >
          Compare vs {{ baselineId }}
        </button>
      </div>
    </div>

    <ComparePanel
      v-if="viewMode === 'compare' && comparePackages.length >= 2"
      eyebrow="HEAD-TO-HEAD · REACTIVITY &amp; STATE"
      :packages="comparePackages"
      v-model:left="compareLeft"
      v-model:right="compareRight"
      :groups="compareGroups"
    />

    <Table
      v-else
      :columns="myColumns"
      :records="data"
      :initial-sort="{ key: 'operations', direction: 'desc' }"
    >
      <template #cell-name="{ record, value }">
        <span class="dm-name-cell">
          <a :href="record.nameUrl" class="dm-pkg-link">{{ value }}</a>
          <span v-if="record.paradigm" class="dm-paradigm">{{ record.paradigm }}</span>
          <span v-if="record.warningMessage" class="dm-warn" :title="record.warningMessage" aria-label="Warning">⚠</span>
          <button
            v-if="comparePackages.length >= 2"
            type="button"
            class="dm-row-cmp"
            :title="`Compare ${value}`"
            @click="openCompareFor(value)"
          >
            vs
          </button>
        </span>
      </template>
      <template #cell-operations="{ value }">
        {{ Math.round(Number(value)).toLocaleString() }} <span class="dm-unit">ops/s</span>
      </template>
      <template #cell-vsBaselinePct="{ value }">
        <span
          class="dm-delta-cell"
          :class="typeof value === 'number' ? (value >= 0 ? 'is-gain' : 'is-loss') : ''"
        >
          {{ formatDeltaPct(value) }}
        </span>
      </template>
      <template #cell-time="{ value }">
        {{ Number(value).toLocaleString(undefined, { maximumFractionDigits: 1 }) }} <span class="dm-unit">ns/op</span>
      </template>
      <template #cell-p99="{ value }">
        {{ Number(value).toLocaleString(undefined, { maximumFractionDigits: 1 }) }} <span class="dm-unit">ns</span>
      </template>
      <template #cell-memory="{ value }">
        {{ value ?? 'N/A' }} <span v-if="value != null" class="dm-unit">MB</span>
      </template>
      <template #cell-size="{ value }">
        {{ value ?? 'N/A' }} <span v-if="value != null" class="dm-unit">MB</span>
      </template>
    </Table>

    <div class="dm-specs">
      <span v-for="spec in specs" :key="spec.label">
        <strong>{{ spec.label }}</strong>{{ spec.value }}
      </span>
    </div>
  </section>
</template>

<style scoped>
.dm-head-grid {
  display: grid;
  grid-template-columns: 1fr 1fr;
  align-items: end;
  gap: 32px;
  margin-bottom: 36px;
}
.dm-toolbar {
  display: flex;
  flex-wrap: wrap;
  align-items: center;
  justify-content: space-between;
  gap: 12px;
  margin-bottom: 20px;
}
.dm-toolbar-right {
  display: flex;
  flex-wrap: wrap;
  gap: 10px;
}
.dm-segmented {
  display: inline-flex;
  padding: 3px;
  border: 1px solid var(--vp-c-divider);
  border-radius: 8px;
  background: var(--vp-c-bg-soft);
  gap: 3px;
}
.dm-seg-btn {
  padding: 6px 14px;
  border: none;
  border-radius: 6px;
  background: transparent;
  color: var(--vp-c-text-2);
  font-size: 13px;
  font-weight: 500;
  cursor: pointer;
}
.dm-seg-btn.is-active {
  background: var(--vp-c-bg-elv);
  color: var(--vp-c-brand-1);
  font-weight: 600;
  box-shadow: 0 1px 3px rgba(48, 43, 41, 0.08);
}
.dm-dropdown-item {
  display: flex;
  width: 100%;
  align-items: center;
  justify-content: space-between;
  padding: 7px 10px;
  border-radius: 5px;
  font-size: 12px;
  color: var(--vp-c-text-1);
  background: none;
  border: none;
  cursor: pointer;
}
.dm-dropdown-item:hover {
  background: var(--vp-c-brand-soft);
}
.dm-check {
  color: var(--vp-c-brand-1);
  font-weight: 700;
}
.dm-name-cell {
  display: inline-flex;
  align-items: center;
  gap: 8px;
}
.dm-pkg-link {
  color: var(--vp-c-brand-1);
  font-weight: 600;
  text-decoration: none;
}
.dm-pkg-link:hover {
  text-decoration: underline;
}
.dm-paradigm {
  padding: 2px 6px;
  border-radius: 4px;
  font-size: 10px;
  text-transform: uppercase;
  letter-spacing: 0.06em;
  background: var(--vp-c-bg-soft);
  color: var(--vp-c-text-3);
  font-family: ui-monospace, SFMono-Regular, Menlo, Monaco, Consolas, monospace;
}
.dm-warn {
  color: var(--vp-c-yellow-1, #d97706);
  cursor: help;
  font-size: 13px;
}
.dm-row-cmp {
  padding: 2px 7px;
  border: 1px solid var(--vp-c-divider);
  border-radius: 999px;
  background: transparent;
  color: var(--vp-c-text-3);
  font-size: 11px;
  font-family: ui-monospace, SFMono-Regular, Menlo, Monaco, Consolas, monospace;
  cursor: pointer;
}
.dm-row-cmp:hover {
  border-color: var(--vp-c-brand-1);
  color: var(--vp-c-brand-1);
  background: var(--vp-c-brand-soft);
}
.dm-unit {
  font-size: 11px;
  color: var(--vp-c-text-3);
}
.dm-baseline-bar {
  display: flex;
  flex-wrap: wrap;
  align-items: center;
  justify-content: space-between;
  gap: 12px 20px;
  padding: 12px 16px;
  margin-bottom: 14px;
  border: 1px dashed var(--vp-c-divider);
  border-radius: 10px;
  background: var(--vp-c-bg-soft);
  font-size: 13px;
}
.dm-baseline-left {
  display: flex;
  flex-wrap: wrap;
  align-items: center;
  gap: 10px;
}
.dm-baseline-badge {
  padding: 2px 7px;
  border-radius: 4px;
  font-size: 10px;
  font-weight: 700;
  letter-spacing: 0.08em;
  background: var(--vp-c-brand-soft);
  color: var(--vp-c-brand-1);
  font-family: ui-monospace, SFMono-Regular, Menlo, Monaco, Consolas, monospace;
}
.dm-baseline-note {
  font-size: 12px;
  color: var(--vp-c-text-3);
}
.dm-baseline-metrics {
  display: flex;
  flex-wrap: wrap;
  align-items: center;
  gap: 16px;
  font-variant-numeric: tabular-nums;
  color: var(--vp-c-text-1);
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
@media (max-width: 767px) {
  .dm-head-grid {
    grid-template-columns: 1fr;
    gap: 16px;
  }
}
</style>
