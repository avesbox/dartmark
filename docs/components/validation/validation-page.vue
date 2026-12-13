<script setup lang="ts">
import { computed, onMounted, ref } from 'vue'
import Table, { Column } from '../table.vue'
import { Mapper, ValidationPackage } from '../benchmarks/benchmarks'
import { useData } from 'vitepress'

const props = defineProps<{
  pkg?: string
}>()

const { params } = useData()

const myColumns: Column[] = [
  { key: 'type', label: 'Metric' },
  { key: 'flat_object', label: 'Flat Object', align: 'right' },
  { key: 'nested_object', label: 'Nested Object', align: 'right' },
  { key: 'deeply_nested_object', label: 'Deeply Nested', align: 'right' },
  { key: 'flat_array', label: 'Flat Array', align: 'right' },
  { key: 'nested_array', label: 'Nested Array', align: 'right' },
  { key: 'deeply_nested_array', label: 'Deeply Nested Array', align: 'right' },
]

const pkg = ref<ValidationPackage | undefined>(undefined)
const data = ref<any[]>([])

const links = computed(() =>
  [
    { label: pkg.value?.publisher, href: pkg.value?.publisherUrl },
    { label: 'pub.dev', href: pkg.value?.name ? 'https://pub.dev/packages/' + pkg.value.name : '' },
    { label: 'Repository', href: pkg.value?.repository },
    { label: 'Homepage', href: pkg.value?.homepage },
  ].filter((item) => item.label && item.href),
)

onMounted(() => {
  const records = Mapper.instance.validationBenchmarks?.results || []
  const target = props?.pkg ?? params.value?.pkg
  pkg.value = Mapper.instance.validationBenchmarks?.packages.find((p) => p.name === target)
  const packageRecords = records.find((v) => v.package === target)?.benchmarks || []
  const rows: Record<string, any>[] = [
    { type: 'SCORE', unit: 'ops/s' },
    { type: 'TIME', unit: 'ns/iter' },
  ]
  for (const record of packageRecords) {
    rows[0][record.name] = Math.round(Number(record.avgScore)).toLocaleString()
    rows[1][record.name] = Number(record.avgTime).toFixed(1)
  }
  data.value = rows
})
</script>

<template>
  <section class="dm-shell dm-page-head">
    <div class="dm-head-grid">
      <div>
        <p class="dm-eyebrow">VALIDATION PACKAGE · {{ pkg?.version ?? 'unknown' }}</p>
        <h1 class="dm-serif-title">{{ pkg?.name }}</h1>
      </div>
      <p class="dm-lead">{{ pkg?.description }}</p>
    </div>

    <div class="dm-links">
      <a
        v-if="pkg?.name"
        :href="'/validation/?compare=' + encodeURIComponent(pkg.name)"
        class="dm-pill"
      >
        ⇄ Compare with another validator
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

    <Table :columns="myColumns" :records="data">
      <template #cell-flat_object="{ record, value }">
        {{ value }} <span class="dm-unit">{{ record.unit }}</span>
      </template>
      <template #cell-nested_object="{ record, value }">
        {{ value }} <span class="dm-unit">{{ record.unit }}</span>
      </template>
      <template #cell-deeply_nested_object="{ record, value }">
        {{ value }} <span class="dm-unit">{{ record.unit }}</span>
      </template>
      <template #cell-flat_array="{ record, value }">
        {{ value }} <span class="dm-unit">{{ record.unit }}</span>
      </template>
      <template #cell-nested_array="{ record, value }">
        {{ value }} <span class="dm-unit">{{ record.unit }}</span>
      </template>
      <template #cell-deeply_nested_array="{ record, value }">
        {{ value }} <span class="dm-unit">{{ record.unit }}</span>
      </template>
    </Table>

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
.dm-unit {
  font-size: 11px;
  color: var(--vp-c-text-3);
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
  .dm-feature-grid {
    grid-template-columns: repeat(2, minmax(0, 1fr));
  }
}
@media (max-width: 767px) {
  .dm-head-grid,
  .dm-feature-grid {
    grid-template-columns: 1fr;
  }
}
</style>
