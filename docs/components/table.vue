<script setup lang="ts">
import { computed, ref } from 'vue'

export interface Column {
  key: string
  label: string
  align?: 'left' | 'center' | 'right'
  editable?: boolean
  sortable?: boolean
  sortDirection?: 'asc' | 'desc'
}

interface InitialSort {
  key: string
  direction?: 'asc' | 'desc'
}

const props = defineProps<{
  columns: Column[]
  records: Record<string, any>[]
  initialSort?: InitialSort
}>()

const emit = defineEmits<{
  (e: 'update:record', rowIndex: number, columnKey: string, value: any): void
}>()

const getDefaultDirection = (column: Column) => column.sortDirection ?? 'asc'

const toComparableNumber = (value: unknown): number | null => {
  if (typeof value === 'number' && Number.isFinite(value)) {
    return value
  }
  if (typeof value === 'string') {
    const trimmed = value.trim()
    if (!trimmed) return null
    const normalized = trimmed.replace(/,/g, '')
    if (!/^-?\d+(\.\d+)?$/.test(normalized)) return null
    const parsed = Number(normalized)
    return Number.isFinite(parsed) ? parsed : null
  }
  return null
}

const resolveInitialSort = () => {
  if (!props.initialSort) return { key: null, direction: 'asc' as const }
  const column = props.columns.find((col) => col.key === props.initialSort?.key)
  if (!column || !column.sortable) return { key: null, direction: 'asc' as const }
  return {
    key: column.key,
    direction: props.initialSort.direction ?? getDefaultDirection(column),
  }
}

const initialSort = resolveInitialSort()
const activeSortKey = ref<string | null>(initialSort.key)
const activeSortDirection = ref<'asc' | 'desc'>(initialSort.direction)

const sortRecords = (a: any, b: any, direction: 'asc' | 'desc') => {
  if (a == null && b == null) return 0
  if (a == null) return direction === 'asc' ? 1 : -1
  if (b == null) return direction === 'asc' ? -1 : 1

  const numericA = toComparableNumber(a)
  const numericB = toComparableNumber(b)
  if (numericA !== null && numericB !== null) {
    return direction === 'asc' ? numericA - numericB : numericB - numericA
  }
  if (numericA !== null) return -1
  if (numericB !== null) return 1

  const compare = String(a).localeCompare(String(b), undefined, {
    numeric: true,
    sensitivity: 'base',
  })
  return direction === 'asc' ? compare : -compare
}

const sortedRecords = computed(() => {
  if (!activeSortKey.value) return props.records
  const sortKey = activeSortKey.value
  const direction = activeSortDirection.value
  return [...props.records].sort((a, b) => sortRecords(a[sortKey], b[sortKey], direction))
})

const handleSort = (column: Column) => {
  if (!column.sortable) return
  if (activeSortKey.value === column.key) {
    activeSortDirection.value = activeSortDirection.value === 'asc' ? 'desc' : 'asc'
    return
  }
  activeSortKey.value = column.key
  activeSortDirection.value = getDefaultDirection(column)
}

const getAriaSort = (column: Column) => {
  if (!column.sortable || activeSortKey.value !== column.key) return 'none'
  return activeSortDirection.value === 'asc' ? 'ascending' : 'descending'
}

const handleInput = (rowIndex: number, columnKey: string, event: Event) => {
  const target = event.target as HTMLInputElement
  emit('update:record', rowIndex, columnKey, target.value)
}
</script>

<template>
  <div class="dm-table-wrap">
    <table class="dm-table">
      <thead>
        <tr>
          <th
            v-for="col in columns"
            :key="col.key"
            :class="[col.align === 'right' ? 'is-right' : col.align === 'center' ? 'is-center' : 'is-left']"
            :aria-sort="getAriaSort(col)"
          >
            <button
              v-if="col.sortable"
              type="button"
              class="dm-sort-btn"
              @click="handleSort(col)"
            >
              <slot :name="`header-${col.key}`" :column="col">
                {{ col.label }}
              </slot>
              <span v-if="activeSortKey === col.key" class="dm-sort-arrow" aria-hidden="true">
                {{ activeSortDirection === 'asc' ? '↑' : '↓' }}
              </span>
            </button>
            <template v-else>
              <slot :name="`header-${col.key}`" :column="col">
                {{ col.label }}
              </slot>
            </template>
          </th>
        </tr>
      </thead>
      <tbody>
        <tr v-for="(record, rowIndex) in sortedRecords" :key="rowIndex">
          <td
            v-for="col in columns"
            :key="col.key"
            :class="[col.align === 'right' ? 'is-right' : col.align === 'center' ? 'is-center' : 'is-left']"
          >
            <slot :name="`cell-${col.key}`" :value="record[col.key]" :record="record" :index="rowIndex">
              <template v-if="col.editable">
                <input
                  type="text"
                  :value="record[col.key]"
                  @input="handleInput(rowIndex, col.key, $event)"
                  class="dm-table-input"
                />
              </template>
              <template v-else>
                {{ record[col.key] }}
              </template>
            </slot>
          </td>
        </tr>
        <tr v-if="!sortedRecords || sortedRecords.length === 0">
          <td :colspan="columns.length" class="dm-table-empty">
            No data available
          </td>
        </tr>
      </tbody>
    </table>
  </div>
</template>

<style scoped>
.dm-table-wrap {
  width: 100%;
  overflow-x: auto;
  border: 1px solid var(--vp-c-divider);
  border-radius: 10px;
  background: var(--vp-c-bg-elv);
}
.dm-table {
  width: 100%;
  border-collapse: collapse;
  font-size: 14px;
}
.dm-table thead {
  background: var(--vp-c-bg-soft);
  border-bottom: 1px solid var(--vp-c-divider);
}
.dm-table th {
  padding: 12px 16px;
  font-size: 11px;
  font-weight: 700;
  letter-spacing: 0.08em;
  text-transform: uppercase;
  color: var(--vp-c-text-2);
  white-space: nowrap;
}
.dm-table tbody tr {
  border-bottom: 1px solid var(--vp-c-divider);
  transition: background 0.12s ease;
}
.dm-table tbody tr:last-child {
  border-bottom: none;
}
.dm-table tbody tr:hover {
  background: var(--vp-c-brand-soft);
}
.dm-table td {
  padding: 14px 16px;
  color: var(--vp-c-text-1);
  font-variant-numeric: tabular-nums;
  white-space: nowrap;
}
.is-left { text-align: left; }
.is-center { text-align: center; }
.is-right { text-align: right; }
.dm-sort-btn {
  display: inline-flex;
  align-items: center;
  gap: 5px;
  background: none;
  border: none;
  padding: 0;
  color: inherit;
  font: inherit;
  letter-spacing: inherit;
  text-transform: inherit;
  cursor: pointer;
}
.dm-sort-btn:hover {
  color: var(--vp-c-brand-1);
}
.dm-sort-arrow {
  color: var(--vp-c-brand-1);
}
.dm-table-empty {
  padding: 32px 16px;
  text-align: center;
  color: var(--vp-c-text-3);
}
.dm-table-input {
  width: 100%;
  background: transparent;
  border: none;
  border-bottom: 1px solid var(--vp-c-divider);
  color: inherit;
}
</style>
