<script setup lang="ts">
import { computed, onBeforeUnmount, onMounted, ref } from 'vue'
import StatCard, { StatItem } from '../stat-card.vue'
import { HttpPackage, HttpScenario, Mapper } from '../benchmarks/benchmarks'
import { useData } from 'vitepress'

const props = defineProps<{
  pkg?: string
}>()

const { params } = useData()

const pkg = ref<HttpPackage | undefined>(undefined)
const stats = ref<StatItem[]>([])
const availableScenarios = ref<HttpScenario[]>([])
const selectedScenario = ref<string | null>(null)
const scenarioDropdownOpen = ref(false)
const scenarioDropdownRef = ref<HTMLElement | null>(null)
const availableConcurrencies = ref<number[]>([])
const selectedConcurrency = ref<number | null>(null)
const concurrencyDropdownOpen = ref(false)
const concurrencyDropdownRef = ref<HTMLElement | null>(null)

const selectedScenarioMeta = computed(() =>
  availableScenarios.value.find((s) => s.id === selectedScenario.value),
)
const baselineId = computed(() => Mapper.instance.getBaselineFrameworkId())
const isBaselinePkg = computed(() =>
  Boolean(pkg.value && (pkg.value.baseline || Mapper.instance.isBaselineFramework(pkg.value.framework))),
)

const formatMb = (bytes?: number) => (bytes && bytes > 0 ? (bytes / (1024 * 1024)).toFixed(2) : 'N/A')

const links = computed(() =>
  [
    { label: pkg.value?.publisher, href: pkg.value?.publisherUrl },
    { label: 'pub.dev', href: pkg.value?.framework ? 'https://pub.dev/packages/' + pkg.value.framework : '' },
    { label: 'Repository', href: pkg.value?.repository },
    { label: 'Homepage', href: pkg.value?.homepage },
  ].filter((item) => item.label && item.href),
)

const updateStats = () => {
  const records = Mapper.instance.backendBenchmarks?.results || []
  const targetFramework = props?.pkg ?? params.value?.pkg
  const rec = records.find(
    (v) =>
      v.framework === targetFramework &&
      v.concurrency === selectedConcurrency.value &&
      (selectedScenario.value == null || v.scenario == null || v.scenario === selectedScenario.value),
  )

  if (!rec) {
    stats.value = []
    return
  }

  const nextStats: StatItem[] = [
    { key: 'rps', label: 'Requests / sec', value: Number(rec.rps).toFixed(2), unit: 'req/s' },
  ]

  if (!isBaselinePkg.value) {
    const vsBaselinePct = Mapper.instance.computeVsBaselinePct(rec)
    if (vsBaselinePct != null) {
      nextStats.push({
        key: 'vsBaselinePct',
        label: `vs ${baselineId.value || 'dart_io'} Baseline`,
        value: `${vsBaselinePct > 0 ? '+' : ''}${vsBaselinePct.toFixed(1)}`,
        unit: '%',
        description: `Throughput gain or overhead relative to the raw ${baselineId.value || 'dart_io'} baseline for the same scenario and concurrency.`,
      })
    }
  }

  nextStats.push(
    { key: 'coldStart', label: 'Cold Start', value: rec.coldStartMs.toFixed(0), unit: 'ms' },
    {
      key: 'stability',
      label: 'Stability (P99 / P95)',
      value: Number(rec.stability ?? 0).toFixed(2),
      unit: 'x',
      description: `Tail jitter ratio at concurrency ${selectedConcurrency.value}: P99 divided by P95 latency. Values closer to 1.0x indicate more consistent latency under load.`,
    },
    { key: 'latency', label: 'Average Latency', value: Number(rec.latency).toFixed(2), unit: 'ms' },
    { key: 'p50', label: 'P50 Latency', value: Number(rec.p50).toFixed(2), unit: 'ms' },
    { key: 'p95', label: 'P95 Latency', value: Number(rec.p95).toFixed(2), unit: 'ms' },
    { key: 'p99', label: 'P99 Latency', value: Number(rec.p99).toFixed(2), unit: 'ms' },
    {
      key: 'memory',
      label: 'Peak Memory',
      value: formatMb(rec.memoryUsedBytes),
      unit: rec.memoryUsedBytes ? 'MB' : '',
      description: 'Peak resident set size (RSS / Linux VmHWM) observed while the server handled active load.',
    },
  )

  if (rec.avgMemoryUsedBytes && rec.avgMemoryUsedBytes > 0) {
    nextStats.push({
      key: 'avgMemory',
      label: 'Avg Memory (Load)',
      value: formatMb(rec.avgMemoryUsedBytes),
      unit: 'MB',
      description: 'Mean RSS sampled every 250ms while oha was actively sending load.',
    })
  }

  if (rec.idleMemoryBytes && rec.idleMemoryBytes > 0) {
    nextStats.push({
      key: 'idleMemory',
      label: 'Idle Memory',
      value: formatMb(rec.idleMemoryBytes),
      unit: 'MB',
      description: 'Baseline RSS measured immediately after server startup before warmup or load.',
    })
  }

  nextStats.push(
    { key: 'size', label: 'Binary Size', value: formatMb(rec.size), unit: rec.size ? 'MB' : '' },
    {
      key: 'throughput',
      label: 'Throughput',
      value: rec.throughput ? (rec.throughput / (1024 * 1024)).toFixed(2) : 'N/A',
      unit: rec.throughput ? 'MB/s' : '',
    },
    {
      key: 'cpuUtilization',
      label: 'CPU Utilization',
      value: Number(rec.cpuUtilization ?? 0).toFixed(2),
      unit: '%',
      description: `Share of total host CPU capacity used by the server process during the benchmark (${rec.logicalProcessors ?? 'available'} logical CPUs).`,
    },
  )

  stats.value = nextStats
}

const handleClickOutside = (event: MouseEvent) => {
  if (concurrencyDropdownRef.value && !concurrencyDropdownRef.value.contains(event.target as Node)) {
    concurrencyDropdownOpen.value = false
  }
  if (scenarioDropdownRef.value && !scenarioDropdownRef.value.contains(event.target as Node)) {
    scenarioDropdownOpen.value = false
  }
}

onMounted(() => {
  document.addEventListener('click', handleClickOutside)
  const records = Mapper.instance.backendBenchmarks?.results || []
  const target = props?.pkg ?? params.value?.pkg
  pkg.value = Mapper.instance.backendBenchmarks?.packages.find((p) => p.framework === target)
  availableScenarios.value = Mapper.instance.getAvailableHttpScenarios()
  selectedScenario.value = availableScenarios.value[0]?.id ?? null
  availableConcurrencies.value = [
    ...new Set(records.filter((v) => v.framework === target).map((v) => v.concurrency)),
  ].sort((a, b) => a - b)
  selectedConcurrency.value = availableConcurrencies.value[0] ?? null
  updateStats()
})

onBeforeUnmount(() => {
  document.removeEventListener('click', handleClickOutside)
})
</script>

<template>
  <section class="dm-shell dm-page-head">
    <div class="dm-head-grid">
      <div>
        <p class="dm-eyebrow">{{ isBaselinePkg ? 'REFERENCE BASELINE' : 'WEB FRAMEWORK' }} · v{{ pkg?.version ?? 'unknown' }}</p>
        <h1 class="dm-serif-title">{{ pkg?.framework }}</h1>
      </div>
      <p class="dm-lead">{{ pkg?.description }}</p>
    </div>

    <div class="dm-links">
      <a
        v-if="pkg?.framework && !isBaselinePkg && baselineId"
        :href="'/web/?a=' + encodeURIComponent(pkg.framework) + '&b=' + encodeURIComponent(baselineId)"
        class="dm-pill"
      >
        ⇄ Compare vs {{ baselineId }}
      </a>
      <a
        v-if="pkg?.framework"
        :href="'/web/?compare=' + encodeURIComponent(pkg.framework)"
        class="dm-pill"
      >
        ⇄ Compare with another framework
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

    <div class="dm-toolbar">
      <div v-if="availableScenarios.length > 1" ref="scenarioDropdownRef" class="relative">
        <button @click="scenarioDropdownOpen = !scenarioDropdownOpen" class="dm-control-btn">
          Scenario: {{ selectedScenarioMeta?.name ?? selectedScenario ?? 'N/A' }}
          <span aria-hidden="true">{{ scenarioDropdownOpen ? '▴' : '▾' }}</span>
        </button>
        <div v-if="scenarioDropdownOpen" class="dm-dropdown">
          <button
            v-for="scenario in availableScenarios"
            :key="scenario.id"
            type="button"
            class="dm-dropdown-item"
            @click="selectedScenario = scenario.id; scenarioDropdownOpen = false; updateStats()"
          >
            <span>{{ scenario.name }}</span>
            <span v-if="selectedScenario === scenario.id" class="dm-check">✓</span>
          </button>
        </div>
      </div>

      <div ref="concurrencyDropdownRef" class="relative">
        <button @click="concurrencyDropdownOpen = !concurrencyDropdownOpen" class="dm-control-btn">
          Concurrency: {{ selectedConcurrency ?? 'N/A' }}
          <span aria-hidden="true">{{ concurrencyDropdownOpen ? '▴' : '▾' }}</span>
        </button>
        <div v-if="concurrencyDropdownOpen" class="dm-dropdown">
          <button
            v-for="concurrency in availableConcurrencies"
            :key="concurrency"
            type="button"
            class="dm-dropdown-item"
            @click="selectedConcurrency = concurrency; concurrencyDropdownOpen = false; updateStats()"
          >
            <span>Concurrency {{ concurrency }}</span>
            <span v-if="selectedConcurrency === concurrency" class="dm-check">✓</span>
          </button>
        </div>
      </div>
    </div>

    <div class="dm-stats-grid">
      <StatCard
        v-for="stat in stats"
        :key="stat.key"
        :label="stat.label"
        :value="stat.value"
        :unit="stat.unit"
        :description="stat.description"
      />
    </div>

    <section v-if="(pkg?.features?.length ?? 0) > 0" class="dm-section dm-features">
      <p class="dm-eyebrow">CAPABILITIES</p>
      <h2 class="dm-section-title">Features</h2>
      <div class="dm-feature-grid">
        <div v-for="(result, index) in pkg?.features.slice(0, 6)" :key="result.title" class="dm-card">
          <span class="dm-feature-num">{{ String(index + 1).padStart(2, '0') }}</span>
          <h3 class="dm-feature-title">{{ result.title }}</h3>
          <p class="dm-feature-desc">{{ result.description }}</p>
        </div>
      </div>
    </section>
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
  margin-bottom: 32px;
}
.dm-toolbar {
  display: flex;
  flex-wrap: wrap;
  justify-content: flex-end;
  gap: 10px;
  margin-bottom: 16px;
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
.dm-stats-grid {
  display: grid;
  grid-template-columns: repeat(3, minmax(0, 1fr));
  gap: 14px;
}
.dm-features {
  margin-top: 56px;
}
.dm-feature-grid {
  display: grid;
  grid-template-columns: repeat(3, minmax(0, 1fr));
  gap: 16px;
  margin-top: 28px;
}
.dm-feature-num {
  font-size: 10px;
  letter-spacing: 0.1em;
  color: var(--vp-c-text-3);
  font-family: ui-monospace, SFMono-Regular, Menlo, Monaco, Consolas, monospace;
}
.dm-feature-title {
  margin: 12px 0 8px;
  font-size: 17px;
  font-weight: 600;
  color: var(--vp-c-text-1);
}
.dm-feature-desc {
  margin: 0;
  font-size: 14px;
  line-height: 1.65;
  color: var(--vp-c-text-2);
}
@media (max-width: 959px) {
  .dm-stats-grid,
  .dm-feature-grid {
    grid-template-columns: repeat(2, minmax(0, 1fr));
  }
}
@media (max-width: 767px) {
  .dm-head-grid,
  .dm-stats-grid,
  .dm-feature-grid {
    grid-template-columns: 1fr;
  }
}
</style>
