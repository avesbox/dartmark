<script setup lang="ts">
import { computed, onBeforeUnmount, onMounted, ref, watch } from 'vue'
import Table, { Column } from '../table.vue'
import ComparePanel, { CompareGroup, ComparePackageOption } from '../compare-panel.vue'
import { HttpScenario, Mapper } from '../benchmarks/benchmarks'
import { QuestionIcon } from '../home/icons'

interface ToggleableColumn extends Column {
  default?: boolean
}

const allColumns: ToggleableColumn[] = [
  { key: 'name', label: 'Package', default: true },
  { key: 'rps', label: 'RPS', align: 'right', sortable: true, sortDirection: 'desc', default: true },
  { key: 'vsBaselinePct', label: 'VS DART:IO', align: 'right', sortable: true, sortDirection: 'desc', default: true },
  { key: 'stability', label: 'STABILITY', align: 'right', sortable: true, sortDirection: 'asc', default: true },
  { key: 'latency', label: 'LATENCY', align: 'right', sortable: true, sortDirection: 'asc', default: true },
  { key: 'tailLatency', label: 'P99', align: 'right', sortable: true, sortDirection: 'asc' },
  { key: 'cpuUtilization', label: 'CPU', align: 'right', sortable: true, sortDirection: 'desc' },
  { key: 'throughput', label: 'THROUGHPUT', align: 'right', sortable: true, sortDirection: 'desc' },
  { key: 'coldStart', label: 'COLD START', align: 'right', sortable: true, sortDirection: 'asc', default: true },
  { key: 'memory', label: 'PEAK MEM', align: 'right', sortable: true, sortDirection: 'asc', default: true },
  { key: 'avgMemory', label: 'AVG MEM', align: 'right', sortable: true, sortDirection: 'asc' },
  { key: 'idleMemory', label: 'IDLE MEM', align: 'right', sortable: true, sortDirection: 'asc' },
  { key: 'size', label: 'BINARY SIZE', align: 'right', sortable: true, sortDirection: 'asc', default: true },
]

const visibleKeys = ref<Set<string>>(new Set(allColumns.filter((c) => c.default).map((c) => c.key)))
const availableScenarios = ref<HttpScenario[]>([])
const selectedScenario = ref<string | null>(null)
const scenarioDropdownOpen = ref(false)
const selectedConcurrency = ref<number | null>(null)
const concurrencyDropdownOpen = ref(false)
const columnDropdownOpen = ref(false)
const viewMode = ref<'leaderboard' | 'compare'>('leaderboard')
const compareLeft = ref('')
const compareRight = ref('')
const columnDropdownRef = ref<HTMLElement | null>(null)
const concurrencyDropdownRef = ref<HTMLElement | null>(null)
const scenarioDropdownRef = ref<HTMLElement | null>(null)

const allData = ref<any[]>([])

const myColumns = computed<Column[]>(() => allColumns.filter((c) => visibleKeys.value.has(c.key)))

const selectedScenarioMeta = computed(() =>
  availableScenarios.value.find((s) => s.id === selectedScenario.value),
)

const availableConcurrencies = computed<number[]>(() => {
  const scoped = selectedScenario.value == null
    ? allData.value
    : allData.value.filter((record) => record.scenario == null || record.scenario === selectedScenario.value)
  const values = [...new Set(scoped.map((record) => record.concurrency).filter((v) => v != null))]
  return values.sort((a, b) => a - b)
})

const data = computed(() => {
  return allData.value.filter((record) => {
    if (record.isBaseline) return false
    if (selectedScenario.value != null && record.scenario != null && record.scenario !== selectedScenario.value) {
      return false
    }
    if (selectedConcurrency.value != null && record.concurrency !== selectedConcurrency.value) {
      return false
    }
    return true
  })
})

const baselineId = computed(() => Mapper.instance.getBaselineFrameworkId())

const baselineRow = computed(() => {
  return allData.value.find((record) => {
    if (!record.isBaseline) return false
    if (selectedScenario.value != null && record.scenario != null && record.scenario !== selectedScenario.value) {
      return false
    }
    if (selectedConcurrency.value != null && record.concurrency !== selectedConcurrency.value) {
      return false
    }
    return true
  })
})

const comparePackages = computed<ComparePackageOption[]>(() => {
  const http = Mapper.instance.backendBenchmarks
  const byRps = [...(http?.results || [])]
    .filter((r) => {
      if (selectedScenario.value != null && r.scenario != null && r.scenario !== selectedScenario.value) {
        return false
      }
      return selectedConcurrency.value == null || r.concurrency === selectedConcurrency.value
    })
    .sort((a, b) => {
      const aBase = a.isBaseline || Mapper.instance.isBaselineFramework(a.framework)
      const bBase = b.isBaseline || Mapper.instance.isBaselineFramework(b.framework)
      if (aBase !== bBase) return aBase ? 1 : -1
      return b.rps - a.rps
    })
  const seen = new Set<string>()
  const list: ComparePackageOption[] = []
  for (const r of byRps) {
    if (seen.has(r.framework)) continue
    seen.add(r.framework)
    const isBase = r.isBaseline || Mapper.instance.isBaselineFramework(r.framework)
    list.push({
      id: r.framework,
      version: isBase ? 'baseline' : (r.version ? `v${r.version}` : undefined),
      href: '/web/' + r.framework,
    })
  }
  return list
})

const compareGroups = computed<CompareGroup[]>(() => {
  const httpResults = Mapper.instance.backendBenchmarks?.results || []
  const matches = (rec: any, fw: string) =>
    rec.framework === fw &&
    rec.concurrency === selectedConcurrency.value &&
    (selectedScenario.value == null || rec.scenario == null || rec.scenario === selectedScenario.value)
  const l = httpResults.find((rec) => matches(rec, compareLeft.value))
  const r = httpResults.find((rec) => matches(rec, compareRight.value))
  const toMb = (b?: number) => (b && b > 0 ? Number((b / (1024 * 1024)).toFixed(2)) : null)

  const memoryMetrics = [
    { key: 'memory', label: 'Peak Memory (RSS)', unit: 'MB', leftValue: toMb(l?.memoryUsedBytes), rightValue: toMb(r?.memoryUsedBytes), higherIsBetter: false },
  ]
  if (l?.avgMemoryUsedBytes || r?.avgMemoryUsedBytes) {
    memoryMetrics.push({
      key: 'avgMemory',
      label: 'Avg Memory (Load)',
      unit: 'MB',
      leftValue: toMb(l?.avgMemoryUsedBytes),
      rightValue: toMb(r?.avgMemoryUsedBytes),
      higherIsBetter: false,
    })
  }
  if (l?.idleMemoryBytes || r?.idleMemoryBytes) {
    memoryMetrics.push({
      key: 'idleMemory',
      label: 'Idle Memory',
      unit: 'MB',
      leftValue: toMb(l?.idleMemoryBytes),
      rightValue: toMb(r?.idleMemoryBytes),
      higherIsBetter: false,
    })
  }
  memoryMetrics.push({
    key: 'size',
    label: 'AOT Binary Size',
    unit: 'MB',
    leftValue: toMb(l?.size),
    rightValue: toMb(r?.size),
    higherIsBetter: false,
  })

  return [
    {
      title: 'Throughput & Latency',
      metrics: [
        { key: 'rps', label: 'Requests / sec', unit: 'req/s', leftValue: l ? Number(l.rps.toFixed(2)) : null, rightValue: r ? Number(r.rps.toFixed(2)) : null, higherIsBetter: true },
        { key: 'throughput', label: 'Data Throughput', unit: 'MB/s', leftValue: toMb(l?.throughput), rightValue: toMb(r?.throughput), higherIsBetter: true },
        { key: 'latency', label: 'Average Latency', unit: 'ms', leftValue: l ? Number(l.latency.toFixed(2)) : null, rightValue: r ? Number(r.latency.toFixed(2)) : null, leftSub: l ? `P50 ${l.p50.toFixed(2)} ms` : undefined, rightSub: r ? `P50 ${r.p50.toFixed(2)} ms` : undefined, higherIsBetter: false },
        { key: 'p99', label: 'P99 Tail Latency', unit: 'ms', leftValue: l ? Number(l.p99.toFixed(2)) : null, rightValue: r ? Number(r.p99.toFixed(2)) : null, leftSub: l ? `P95 ${l.p95.toFixed(2)} ms` : undefined, rightSub: r ? `P95 ${r.p95.toFixed(2)} ms` : undefined, higherIsBetter: false },
      ],
    },
    {
      title: 'Memory & Binary Footprint',
      metrics: memoryMetrics,
    },
    {
      title: 'Stability & Efficiency',
      metrics: [
        { key: 'stability', label: 'Stability (P99 / P95)', unit: 'x', leftValue: l ? Number(l.stability.toFixed(2)) : null, rightValue: r ? Number(r.stability.toFixed(2)) : null, higherIsBetter: false },
        { key: 'coldStart', label: 'Cold Start', unit: 'ms', leftValue: l ? l.coldStartMs : null, rightValue: r ? r.coldStartMs : null, higherIsBetter: false },
        { key: 'cpu', label: 'CPU Utilization', unit: '%', leftValue: l?.cpuUtilization != null ? Number(l.cpuUtilization.toFixed(2)) : null, rightValue: r?.cpuUtilization != null ? Number(r.cpuUtilization.toFixed(2)) : null, higherIsBetter: false },
      ],
    },
  ]
})

const openCompareFor = (framework: string, opponent?: string) => {
  const ids = comparePackages.value.map((p) => p.id)
  compareLeft.value = framework
  if (opponent && ids.includes(opponent) && opponent !== framework) {
    compareRight.value = opponent
  } else if (!compareRight.value || compareRight.value === framework) {
    compareRight.value = ids.find((id) => id !== framework) ?? framework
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

const optionalColumns = computed(() => allColumns.filter((c) => c.key !== 'name'))

const toggleColumn = (key: string) => {
  const next = new Set(visibleKeys.value)
  if (next.has(key)) next.delete(key)
  else next.add(key)
  visibleKeys.value = next
}

const handleClickOutside = (event: MouseEvent) => {
  if (columnDropdownRef.value && !columnDropdownRef.value.contains(event.target as Node)) {
    columnDropdownOpen.value = false
  }
  if (concurrencyDropdownRef.value && !concurrencyDropdownRef.value.contains(event.target as Node)) {
    concurrencyDropdownOpen.value = false
  }
  if (scenarioDropdownRef.value && !scenarioDropdownRef.value.contains(event.target as Node)) {
    scenarioDropdownOpen.value = false
  }
}

const specs = ref<{ label: string; value: string }[]>([])
const iconTrigger = ref<HTMLElement | null>(null)
const tooltipVisible = ref(false)
const tooltipPosition = ref({ top: 0, left: 0 })
const tooltipId = 'stability-tooltip'

const updateTooltipPosition = (target?: EventTarget | null) => {
  const element = (target as HTMLElement | null) ?? iconTrigger.value
  if (!element) return
  const rect = element.getBoundingClientRect()
  const maxLeft = Math.max(16, window.innerWidth - 352)
  tooltipPosition.value = {
    top: rect.bottom + 8,
    left: Math.min(rect.left, maxLeft),
  }
}

const showTooltip = (event?: MouseEvent | FocusEvent) => {
  updateTooltipPosition(event?.currentTarget)
  tooltipVisible.value = true
}

const hideTooltip = () => {
  tooltipVisible.value = false
}

const syncTooltipPosition = () => {
  if (!tooltipVisible.value) return
  updateTooltipPosition()
}

const formatMb = (bytes?: number) => (bytes && bytes > 0 ? (bytes / (1024 * 1024)).toFixed(2) : 'N/A')

onMounted(() => {
  window.addEventListener('scroll', syncTooltipPosition, true)
  window.addEventListener('resize', syncTooltipPosition)
  document.addEventListener('click', handleClickOutside)

  const http = Mapper.instance.backendBenchmarks
  const records = http?.results || []
  for (const record of records) {
    const isBase = Boolean(record.isBaseline || Mapper.instance.isBaselineFramework(record.framework))
    allData.value.push({
      name: record.framework,
      isBaseline: isBase,
      vsBaselinePct: Mapper.instance.computeVsBaselinePct(record),
      scenario: record.scenario ?? null,
      scenarioName: record.scenarioName ?? record.scenario ?? null,
      coldStart: record.coldStartMs,
      coldStart_unit: 'ms',
      rps: Number(record.rps).toFixed(2),
      rps_unit: 'req/s',
      latency: Number(record.latency).toFixed(2),
      latency_unit: 'ms',
      p50: Number(record.p50).toFixed(2),
      p50_unit: 'ms',
      p95: Number(record.p95).toFixed(2),
      p95_unit: 'ms',
      tailLatency: Number(record.p99).toFixed(2),
      tailLatency_unit: 'ms',
      stability_unit: 'x',
      stability: Number(record.stability).toFixed(2),
      nameUrl: '/web/' + record.framework,
      memory: formatMb(record.memoryUsedBytes),
      memory_unit: 'MB',
      avgMemory: formatMb(record.avgMemoryUsedBytes),
      avgMemory_unit: 'MB',
      idleMemory: formatMb(record.idleMemoryBytes),
      idleMemory_unit: 'MB',
      size: formatMb(record.size),
      size_unit: 'MB',
      errors: record.errors ?? 0,
      concurrency: record.concurrency ?? 'N/A',
      cpuUtilization: record.cpuUtilization != null ? Number(record.cpuUtilization).toFixed(2) : 'N/A',
      cpuUtilization_unit: '%',
      throughput: record.throughput != null ? (record.throughput / (1024 * 1024)).toFixed(2) : 'N/A',
      throughput_unit: 'MB/s',
    })
  }

  availableScenarios.value = Mapper.instance.getAvailableHttpScenarios()
  selectedScenario.value = availableScenarios.value[0]?.id ?? null
  selectedConcurrency.value = availableConcurrencies.value[0] ?? null

  const sortedIds = [...records]
    .filter((r) =>
      r.concurrency === selectedConcurrency.value &&
      (selectedScenario.value == null || r.scenario == null || r.scenario === selectedScenario.value),
    )
    .sort((a, b) => {
      const aBase = a.isBaseline || Mapper.instance.isBaselineFramework(a.framework)
      const bBase = b.isBaseline || Mapper.instance.isBaselineFramework(b.framework)
      if (aBase !== bBase) return aBase ? 1 : -1
      return b.rps - a.rps
    })
    .map((r) => r.framework)
  const params = new URLSearchParams(window.location.search)
  const reqA = params.get('compare') ?? params.get('a')
  const reqB = params.get('b')
  compareLeft.value = reqA && sortedIds.includes(reqA) ? reqA : (sortedIds[0] ?? '')
  compareRight.value =
    reqB && sortedIds.includes(reqB) && reqB !== compareLeft.value
      ? reqB
      : (sortedIds.find((id) => id !== compareLeft.value) ?? compareLeft.value)
  if (reqA || reqB) {
    viewMode.value = 'compare'
  }

  const first = records[0]
  specs.value = [
    { label: 'DATE', value: http?.date ? new Date(http.date).toLocaleDateString() : 'N/A' },
    { label: 'CPU', value: http?.cpu ?? first?.cpu ?? 'N/A' },
    { label: 'MEMORY', value: http?.memory ?? first?.memory ?? 'N/A' },
    { label: 'OS', value: http?.system ?? first?.system ?? 'N/A' },
    { label: 'DART', value: (http?.dart ?? 'N/A').split(' ')[0] },
    { label: 'MEMORY METRIC', value: 'Active-load sampled RSS / VmHWM' },
    { label: 'TOOL', value: 'OHA 1.13.0' },
  ]
})

onBeforeUnmount(() => {
  window.removeEventListener('scroll', syncTooltipPosition, true)
  window.removeEventListener('resize', syncTooltipPosition)
  document.removeEventListener('click', handleClickOutside)
})
</script>

<template>
  <section class="dm-shell dm-page-head">
    <div class="dm-head-grid">
      <div>
        <p class="dm-eyebrow">WEB BENCHMARKS</p>
        <h1 class="dm-serif-title">Web Frameworks</h1>
      </div>
      <p class="dm-lead">
        {{ selectedScenarioMeta?.description || 'Multi-scenario HTTP benchmarks comparing throughput, tail latency, CPU utilization, and active-load memory consumption across Dart server frameworks.' }}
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

      <div class="dm-toolbar-right">
        <div v-if="availableScenarios.length > 1" ref="scenarioDropdownRef" class="relative">
          <button @click="scenarioDropdownOpen = !scenarioDropdownOpen" class="dm-control-btn">
            Scenario: {{ selectedScenarioMeta?.name ?? selectedScenario ?? 'All' }}
            <span aria-hidden="true">{{ scenarioDropdownOpen ? '▴' : '▾' }}</span>
          </button>
          <div v-if="scenarioDropdownOpen" class="dm-dropdown">
            <button
              v-for="scenario in availableScenarios"
              :key="scenario.id"
              type="button"
              class="dm-dropdown-item"
              @click="selectedScenario = scenario.id; scenarioDropdownOpen = false"
            >
              <span>{{ scenario.name }}</span>
              <span v-if="selectedScenario === scenario.id" class="dm-check">✓</span>
            </button>
          </div>
        </div>

        <div ref="concurrencyDropdownRef" class="relative">
          <button @click="concurrencyDropdownOpen = !concurrencyDropdownOpen" class="dm-control-btn">
            Concurrency: {{ selectedConcurrency ?? 'All' }}
            <span aria-hidden="true">{{ concurrencyDropdownOpen ? '▴' : '▾' }}</span>
          </button>
          <div v-if="concurrencyDropdownOpen" class="dm-dropdown">
            <button
              v-for="concurrency in availableConcurrencies"
              :key="concurrency"
              type="button"
              class="dm-dropdown-item"
              @click="selectedConcurrency = concurrency; concurrencyDropdownOpen = false"
            >
              <span>Concurrency {{ concurrency }}</span>
              <span v-if="selectedConcurrency === concurrency" class="dm-check">✓</span>
            </button>
          </div>
        </div>

        <div v-if="viewMode === 'leaderboard'" ref="columnDropdownRef" class="relative">
          <button @click="columnDropdownOpen = !columnDropdownOpen" class="dm-control-btn">
            Columns
            <span aria-hidden="true">{{ columnDropdownOpen ? '▴' : '▾' }}</span>
          </button>
          <div v-if="columnDropdownOpen" class="dm-dropdown">
            <label v-for="col in optionalColumns" :key="col.key" class="dm-dropdown-item">
              <span class="flex items-center gap-2">
                <input
                  type="checkbox"
                  :checked="visibleKeys.has(col.key)"
                  @change="toggleColumn(col.key)"
                  class="dm-checkbox"
                />
                <span>{{ col.label }}</span>
              </span>
            </label>
          </div>
        </div>
      </div>
    </div>

    <div v-if="viewMode === 'leaderboard' && baselineRow" class="dm-baseline-bar">
      <div class="dm-baseline-left">
        <span class="dm-baseline-badge">BASELINE</span>
        <a :href="baselineRow.nameUrl" class="dm-pkg-link">{{ baselineRow.name }}</a>
        <span class="dm-baseline-note">Reference floor (excluded from rankings)</span>
      </div>
      <div class="dm-baseline-metrics">
        <span><strong>{{ Number(baselineRow.rps).toLocaleString(undefined, { maximumFractionDigits: 0 }) }}</strong> <span class="dm-unit">req/s</span></span>
        <span><strong>{{ baselineRow.latency }}</strong> <span class="dm-unit">ms avg</span></span>
        <span><strong>{{ baselineRow.tailLatency }}</strong> <span class="dm-unit">ms p99</span></span>
        <span><strong>{{ baselineRow.memory }}</strong> <span v-if="baselineRow.memory !== 'N/A'" class="dm-unit">MB</span></span>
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
      eyebrow="HEAD-TO-HEAD · WEB FRAMEWORKS"
      :context-label="[selectedScenarioMeta?.name, selectedConcurrency != null ? `Concurrency ${selectedConcurrency}` : null].filter(Boolean).join(' · ') || undefined"
      :packages="comparePackages"
      v-model:left="compareLeft"
      v-model:right="compareRight"
      :groups="compareGroups"
    />

    <Table
      v-else
      :columns="myColumns"
      :records="data"
      :initial-sort="{ key: 'rps', direction: 'desc' }"
    >
      <template #header-stability="{ column }">
        <span class="inline-flex items-center gap-1">
          {{ column.label }}
          <span
            ref="iconTrigger"
            class="dm-help-icon"
            tabindex="0"
            aria-label="What does stability mean?"
            :aria-describedby="tooltipVisible ? tooltipId : undefined"
            @mouseenter="showTooltip"
            @mouseleave="hideTooltip"
            @focus="showTooltip"
            @blur="hideTooltip"
          >
            <QuestionIcon class="w-3.5! h-3.5!" />
          </span>
        </span>
      </template>
      <template #cell-name="{ record, value }">
        <span class="dm-name-cell">
          <a :href="record.nameUrl" class="dm-pkg-link">{{ value }}</a>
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
      <template #cell-rps="{ record, value }">
        {{ value }} <span class="dm-unit">{{ record.rps_unit }}</span>
      </template>
      <template #cell-vsBaselinePct="{ value }">
        <span
          class="dm-delta-cell"
          :class="typeof value === 'number' ? (value >= 0 ? 'is-gain' : 'is-loss') : ''"
        >
          {{ formatDeltaPct(value) }}
        </span>
      </template>
      <template #cell-stability="{ record, value }">
        {{ value }}<span class="dm-unit">{{ record.stability_unit }}</span>
      </template>
      <template #cell-latency="{ record, value }">
        {{ value }} <span class="dm-unit">{{ record.latency_unit }}</span>
      </template>
      <template #cell-tailLatency="{ record, value }">
        {{ value }} <span class="dm-unit">{{ record.tailLatency_unit }}</span>
      </template>
      <template #cell-coldStart="{ record, value }">
        {{ value }} <span class="dm-unit">{{ record.coldStart_unit }}</span>
      </template>
      <template #cell-throughput="{ record, value }">
        {{ value }} <span class="dm-unit">{{ record.throughput_unit }}</span>
      </template>
      <template #cell-cpuUtilization="{ record, value }">
        {{ value }}<span class="dm-unit">{{ record.cpuUtilization_unit }}</span>
      </template>
      <template #cell-memory="{ record, value }">
        {{ value }} <span v-if="value !== 'N/A'" class="dm-unit">{{ record.memory_unit }}</span>
      </template>
      <template #cell-avgMemory="{ record, value }">
        {{ value }} <span v-if="value !== 'N/A'" class="dm-unit">{{ record.avgMemory_unit }}</span>
      </template>
      <template #cell-idleMemory="{ record, value }">
        {{ value }} <span v-if="value !== 'N/A'" class="dm-unit">{{ record.idleMemory_unit }}</span>
      </template>
      <template #cell-size="{ record, value }">
        {{ value }} <span v-if="value !== 'N/A'" class="dm-unit">{{ record.size_unit }}</span>
      </template>
    </Table>

    <div class="dm-specs">
      <span v-for="spec in specs" :key="spec.label">
        <strong>{{ spec.label }}</strong>{{ spec.value }}
      </span>
    </div>

    <teleport to="body">
      <div
        v-if="tooltipVisible"
        :id="tooltipId"
        class="dm-tooltip"
        :style="{ top: `${tooltipPosition.top}px`, left: `${tooltipPosition.left}px` }"
        role="tooltip"
      >
        Tail jitter ratio (P99 / P95 latency). Values closer to 1.0x indicate more consistent latency under load.
      </div>
    </teleport>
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
  transition: background 0.15s ease, color 0.15s ease;
}
.dm-seg-btn:hover {
  color: var(--vp-c-text-1);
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
.dm-checkbox {
  accent-color: var(--vp-c-brand-1);
}
.dm-name-cell {
  display: inline-flex;
  align-items: center;
  gap: 10px;
}
.dm-pkg-link {
  color: var(--vp-c-brand-1);
  font-weight: 600;
  text-decoration: none;
}
.dm-pkg-link:hover {
  text-decoration: underline;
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
  transition: border-color 0.15s ease, color 0.15s ease, background 0.15s ease;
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
.dm-help-icon {
  color: var(--vp-c-text-3);
  cursor: help;
  display: inline-flex;
}
.dm-help-icon:hover {
  color: var(--vp-c-brand-1);
}
@media (max-width: 767px) {
  .dm-head-grid {
    grid-template-columns: 1fr;
    gap: 16px;
  }
}
</style>
