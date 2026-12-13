<script setup lang="ts">
import { computed, onBeforeUnmount, onMounted, ref, watch } from 'vue'
import Table, { Column } from '../table.vue'
import ComparePanel, { CompareGroup, ComparePackageOption } from '../compare-panel.vue'
import { Mapper } from '../benchmarks/benchmarks'

const caseLabels: Record<string, string> = {
  flat_object: 'Flat Object',
  nested_object: 'Nested Object',
  deeply_nested_object: 'Deeply Nested Object',
  flat_array: 'Flat Array',
  nested_array: 'Nested Array',
  deeply_nested_array: 'Deeply Nested Array',
}

const myColumns: Column[] = [
  { key: 'name', label: 'Package' },
  { key: 'operations', label: 'SCORE', align: 'right', sortable: true, sortDirection: 'desc' },
  { key: 'time', label: 'TIME', align: 'right', sortable: true, sortDirection: 'asc' },
]

const selectedCase = ref<string>('flat_object')
const caseDropdownOpen = ref(false)
const viewMode = ref<'leaderboard' | 'compare'>('leaderboard')
const compareLeft = ref('')
const compareRight = ref('')
const caseDropdownRef = ref<HTMLElement | null>(null)

const availableCases = computed<string[]>(() => {
  const first = Mapper.instance.validationBenchmarks?.results?.[0]
  return first ? first.benchmarks.map((b) => b.name) : Object.keys(caseLabels)
})

const comparePackages = computed<ComparePackageOption[]>(() =>
  [...(Mapper.instance.validationBenchmarks?.results || [])]
    .sort((a, b) => (b.benchmarks[0]?.avgScore ?? 0) - (a.benchmarks[0]?.avgScore ?? 0))
    .map((r) => ({
      id: r.package,
      version: r.version,
      href: '/validation/' + r.package,
    })),
)

const compareGroups = computed<CompareGroup[]>(() => {
  const results = Mapper.instance.validationBenchmarks?.results || []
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
      leftSub: lb ? `${lb.avgTime.toFixed(1)} ns/iter` : undefined,
      rightSub: rb ? `${rb.avgTime.toFixed(1)} ns/iter` : undefined,
      higherIsBetter: true,
    }
  }

  const objectCases = availableCases.value.filter((c) => c.endsWith('_object'))
  const arrayCases = availableCases.value.filter((c) => c.endsWith('_array'))
  const otherCases = availableCases.value.filter(
    (c) => !c.endsWith('_object') && !c.endsWith('_array'),
  )

  const groups: CompareGroup[] = []
  if (objectCases.length) {
    groups.push({ title: 'Object Schemas', metrics: objectCases.map(buildMetric) })
  }
  if (arrayCases.length) {
    groups.push({ title: 'Array Schemas', metrics: arrayCases.map(buildMetric) })
  }
  if (otherCases.length) {
    groups.push({ title: 'Other Workloads', metrics: otherCases.map(buildMetric) })
  }
  return groups
})

const openCompareFor = (pkgName: string) => {
  const ids = comparePackages.value.map((p) => p.id)
  compareLeft.value = pkgName
  if (!compareRight.value || compareRight.value === pkgName) {
    compareRight.value = ids.find((id) => id !== pkgName) ?? pkgName
  }
  viewMode.value = 'compare'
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

const data = computed(() => {
  const records = Mapper.instance.validationBenchmarks?.results || []
  return records
    .map((record) => {
      const bench =
        record.benchmarks.find((b) => b.name === selectedCase.value) ?? record.benchmarks[0]
      if (!bench) return null
      return {
        name: record.package,
        operations: Number(bench.avgScore.toFixed(2)),
        time: Number(bench.avgTime.toFixed(2)),
        time_unit: 'ns/iter',
        operations_unit: 'ops/s',
        nameUrl: '/validation/' + record.package,
      }
    })
    .filter((row): row is NonNullable<typeof row> => row !== null)
})

const specs = computed(() => {
  const val = Mapper.instance.validationBenchmarks
  return [
    { label: 'DATE', value: val?.date ? new Date(val.date).toLocaleDateString() : 'N/A' },
    { label: 'CPU', value: val?.cpu || 'N/A' },
    { label: 'MEMORY', value: val?.memory || 'N/A' },
    { label: 'OS', value: val?.system || 'N/A' },
    { label: 'DART', value: (val?.dart ?? 'N/A').split(' ')[0] },
  ]
})

const handleClickOutside = (event: MouseEvent) => {
  if (caseDropdownRef.value && !caseDropdownRef.value.contains(event.target as Node)) {
    caseDropdownOpen.value = false
  }
}

onMounted(() => {
  document.addEventListener('click', handleClickOutside)
  const sortedIds = comparePackages.value.map((p) => p.id)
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
})

onBeforeUnmount(() => {
  document.removeEventListener('click', handleClickOutside)
})
</script>

<template>
  <section class="dm-shell dm-page-head">
    <div class="dm-head-grid">
      <div>
        <p class="dm-eyebrow">VALIDATION BENCHMARKS</p>
        <h1 class="dm-serif-title">Validation Libraries</h1>
      </div>
      <p class="dm-lead">
        Synchronous AOT-compiled validation benchmarks across flat, nested, and array schemas — preflight verified for valid acceptance and invalid rejection before timing.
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

      <div v-if="viewMode === 'leaderboard'" ref="caseDropdownRef" class="relative">
        <button @click="caseDropdownOpen = !caseDropdownOpen" class="dm-control-btn">
          Case: {{ caseLabels[selectedCase] ?? selectedCase }}
          <span aria-hidden="true">{{ caseDropdownOpen ? '▴' : '▾' }}</span>
        </button>
        <div v-if="caseDropdownOpen" class="dm-dropdown">
          <button
            v-for="benchCase in availableCases"
            :key="benchCase"
            type="button"
            class="dm-dropdown-item"
            @click="selectedCase = benchCase; caseDropdownOpen = false"
          >
            <span>{{ caseLabels[benchCase] ?? benchCase }}</span>
            <span v-if="selectedCase === benchCase" class="dm-check">✓</span>
          </button>
        </div>
      </div>
    </div>

    <ComparePanel
      v-if="viewMode === 'compare' && comparePackages.length >= 2"
      eyebrow="HEAD-TO-HEAD · VALIDATION LIBRARIES"
      context-label="All 6 schema workloads"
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
      <template #cell-operations="{ record, value }">
        {{ value.toLocaleString() }} <span class="dm-unit">{{ record.operations_unit }}</span>
      </template>
      <template #cell-time="{ record, value }">
        {{ value }} <span class="dm-unit">{{ record.time_unit }}</span>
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
@media (max-width: 767px) {
  .dm-head-grid {
    grid-template-columns: 1fr;
    gap: 16px;
  }
}
</style>
