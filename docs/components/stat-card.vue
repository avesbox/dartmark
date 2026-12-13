<script setup lang="ts">
import { computed, onBeforeUnmount, onMounted, ref } from 'vue'
import { QuestionIcon } from './home/icons'

export interface StatItem {
  key: string
  unit: string
  label: string
  value: string | number
  description?: string
}

const props = defineProps<StatItem>()

const iconTrigger = ref<HTMLElement | null>(null)
const tooltipVisible = ref(false)
const tooltipPosition = ref({ top: 0, left: 0 })
const tooltipId = computed(() => `stat-tooltip-${props.key}`)
const hasTooltip = computed(() => Boolean(props.description?.trim()))
const tooltipLabel = computed(() => `More information about ${props.label}`)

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
  if (!hasTooltip.value) return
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

onMounted(() => {
  window.addEventListener('scroll', syncTooltipPosition, true)
  window.addEventListener('resize', syncTooltipPosition)
})

onBeforeUnmount(() => {
  window.removeEventListener('scroll', syncTooltipPosition, true)
  window.removeEventListener('resize', syncTooltipPosition)
})
</script>

<template>
  <div class="dm-stat">
    <div class="dm-stat-label">
      <span>{{ props.label }}</span>
      <span
        v-if="hasTooltip"
        ref="iconTrigger"
        class="dm-stat-help"
        tabindex="0"
        :aria-label="tooltipLabel"
        :aria-describedby="tooltipVisible ? tooltipId : undefined"
        @mouseenter="showTooltip"
        @mouseleave="hideTooltip"
        @focus="showTooltip"
        @blur="hideTooltip"
      >
        <QuestionIcon class="w-3.5! h-3.5!" />
      </span>
    </div>
    <div class="dm-stat-value">
      {{ props.value }}
      <span class="dm-stat-unit">{{ props.unit }}</span>
    </div>
    <teleport to="body">
      <div
        v-if="tooltipVisible && hasTooltip"
        :id="tooltipId"
        class="dm-tooltip"
        :style="{ top: `${tooltipPosition.top}px`, left: `${tooltipPosition.left}px` }"
        role="tooltip"
      >
        {{ props.description }}
      </div>
    </teleport>
  </div>
</template>

<style scoped>
.dm-stat {
  display: flex;
  flex-direction: column;
  gap: 8px;
  padding: 18px 20px;
  border: 1px solid var(--vp-c-divider);
  border-radius: 10px;
  background: var(--vp-c-bg-elv);
}
.dm-stat-label {
  display: flex;
  align-items: center;
  justify-content: space-between;
  gap: 8px;
  font-size: 11px;
  font-weight: 700;
  letter-spacing: 0.08em;
  text-transform: uppercase;
  color: var(--vp-c-text-3);
}
.dm-stat-help {
  color: var(--vp-c-text-3);
  cursor: help;
  display: inline-flex;
}
.dm-stat-help:hover {
  color: var(--vp-c-brand-1);
}
.dm-stat-value {
  font-size: 22px;
  font-weight: 600;
  letter-spacing: -0.02em;
  color: var(--vp-c-text-1);
  font-variant-numeric: tabular-nums;
}
.dm-stat-unit {
  font-size: 12px;
  font-weight: 500;
  color: var(--vp-c-text-3);
  margin-left: 2px;
}
</style>
