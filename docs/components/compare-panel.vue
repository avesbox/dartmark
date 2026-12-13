<script setup lang="ts">
import { computed, ref } from 'vue'

export interface CompareMetric {
  key: string
  label: string
  unit?: string
  leftValue: number | null
  rightValue: number | null
  leftSub?: string
  rightSub?: string
  higherIsBetter: boolean
}

export interface CompareGroup {
  title: string
  metrics: CompareMetric[]
}

export interface ComparePackageOption {
  id: string
  version?: string
  href: string
}

const props = defineProps<{
  eyebrow: string
  contextLabel?: string
  packages: ComparePackageOption[]
  left: string
  right: string
  groups: CompareGroup[]
}>()

const emit = defineEmits<{
  (e: 'update:left', value: string): void
  (e: 'update:right', value: string): void
}>()

const copied = ref(false)
let copyTimer: ReturnType<typeof setTimeout> | undefined

const leftMeta = computed(() => props.packages.find((p) => p.id === props.left))
const rightMeta = computed(() => props.packages.find((p) => p.id === props.right))

const allMetrics = computed(() => props.groups.flatMap((g) => g.metrics))

const getWinner = (m: CompareMetric): 'left' | 'right' | 'tie' | null => {
  if (m.leftValue == null || m.rightValue == null) return null
  if (!Number.isFinite(m.leftValue) || !Number.isFinite(m.rightValue)) return null
  if (Math.abs(m.leftValue - m.rightValue) < 1e-9) return 'tie'
  const leftWins = m.higherIsBetter
    ? m.leftValue > m.rightValue
    : m.leftValue < m.rightValue
  return leftWins ? 'left' : 'right'
}

const tally = computed(() => {
  let leftWins = 0
  let rightWins = 0
  let comparable = 0
  for (const m of allMetrics.value) {
    const w = getWinner(m)
    if (w === null) continue
    comparable++
    if (w === 'left') leftWins++
    else if (w === 'right') rightWins++
  }
  return { leftWins, rightWins, comparable }
})

const verdict = computed(() => {
  const { leftWins, rightWins, comparable } = tally.value
  if (comparable === 0) return 'No comparable metrics available.'
  if (props.left === props.right) return `Comparing ${props.left} against itself — pick another opponent below.`
  if (leftWins === rightWins) {
    return `${props.left} and ${props.right} are evenly split (${leftWins}–${rightWins} across ${comparable} metrics).`
  }
  const leader = leftWins > rightWins ? props.left : props.right
  const leadCount = Math.max(leftWins, rightWins)
  return `${leader} leads in ${leadCount} of ${comparable} metrics.`
})

const barWidth = (value: number | null, other: number | null): string => {
  if (value == null || !Number.isFinite(value) || value <= 0) return '0%'
  const maxVal = Math.max(value, other != null && Number.isFinite(other) ? other : 0)
  if (maxVal <= 0) return '0%'
  return `${Math.max(4, (value / maxVal) * 100)}%`
}

const formatNumber = (value: number | null): string => {
  if (value == null || !Number.isFinite(value)) return 'N/A'
  if (Math.abs(value) >= 1000) {
    return Math.round(value).toLocaleString()
  }
  return Number(value.toFixed(2)).toLocaleString(undefined, { maximumFractionDigits: 2 })
}

const formatDelta = (m: CompareMetric): string => {
  const w = getWinner(m)
  if (w == null) return 'N/A'
  if (w === 'tie') return 'Equal'
  const a = m.leftValue!
  const b = m.rightValue!
  if (a <= 0 || b <= 0) return '—'

  const leader = w === 'left' ? props.left : props.right
  const hi = Math.max(a, b)
  const lo = Math.min(a, b)
  const ratio = hi / lo

  if (ratio >= 1.5) {
    return `${leader} ${ratio.toFixed(2)}× ${m.higherIsBetter ? 'faster' : 'lower'}`
  }
  const pct = m.higherIsBetter ? ((hi - lo) / lo) * 100 : ((hi - lo) / hi) * 100
  return `${leader} ${m.higherIsBetter ? '+' : '-'}${pct.toFixed(1)}%`
}

const swap = () => {
  emit('update:left', props.right)
  emit('update:right', props.left)
}

const pickOpponent = (pkgId: string) => {
  if (pkgId === props.left) return
  emit('update:right', pkgId)
}

const copyLink = async () => {
  try {
    await navigator.clipboard.writeText(window.location.href)
    copied.value = true
    if (copyTimer) clearTimeout(copyTimer)
    copyTimer = setTimeout(() => {
      copied.value = false
    }, 1800)
  } catch {
    // Clipboard unavailable
  }
}
</script>

<template>
  <div class="dm-cmp">
    <!-- Top Head-to-Head Scorecard -->
    <div class="dm-panel dm-scorecard">
      <div class="dm-panel-bar">
        <div class="dm-bar-left">
          <span class="dm-status-dot" aria-hidden="true"></span>
          <span class="dm-eyebrow">{{ eyebrow }}</span>
          <span v-if="contextLabel" class="dm-context">· {{ contextLabel }}</span>
        </div>
        <button type="button" class="dm-copy-btn" @click="copyLink">
          {{ copied ? '✓ Link copied' : 'Copy link' }}
        </button>
      </div>

      <div class="dm-matchup">
        <div class="dm-side" :class="{ 'is-leading': tally.leftWins > tally.rightWins }">
          <div class="dm-side-top">
            <span class="dm-side-tag is-a">A</span>
            <span v-if="leftMeta?.version" class="dm-side-ver">{{ leftMeta.version }}</span>
            <span class="dm-side-wins">
              <strong>{{ tally.leftWins }}</strong>/{{ tally.comparable }} wins
            </span>
          </div>
          <div class="dm-side-select-row">
            <select
              aria-label="Select Package A"
              :value="left"
              @change="emit('update:left', ($event.target as HTMLSelectElement).value)"
            >
              <option v-for="pkg in packages" :key="pkg.id" :value="pkg.id">
                {{ pkg.id }}
              </option>
            </select>
            <a v-if="leftMeta" :href="leftMeta.href" class="dm-side-link" title="Open package details">↗</a>
          </div>
        </div>

        <button
          type="button"
          class="dm-swap"
          aria-label="Swap compared packages"
          title="Swap A and B"
          @click="swap"
        >
          ⇄
        </button>

        <div class="dm-side" :class="{ 'is-leading': tally.rightWins > tally.leftWins }">
          <div class="dm-side-top">
            <span class="dm-side-tag is-b">B</span>
            <span v-if="rightMeta?.version" class="dm-side-ver">{{ rightMeta.version }}</span>
            <span class="dm-side-wins">
              <strong>{{ tally.rightWins }}</strong>/{{ tally.comparable }} wins
            </span>
          </div>
          <div class="dm-side-select-row">
            <select
              aria-label="Select Package B"
              :value="right"
              @change="emit('update:right', ($event.target as HTMLSelectElement).value)"
            >
              <option v-for="pkg in packages" :key="pkg.id" :value="pkg.id">
                {{ pkg.id }}
              </option>
            </select>
            <a v-if="rightMeta" :href="rightMeta.href" class="dm-side-link" title="Open package details">↗</a>
          </div>
        </div>
      </div>

      <div class="dm-verdict-bar">
        <p class="dm-verdict">{{ verdict }}</p>
        <div class="dm-quick-chips" role="group" aria-label="Quick switch Package B">
          <span class="dm-chips-label">vs</span>
          <button
            v-for="pkg in packages"
            :key="pkg.id"
            type="button"
            class="dm-chip"
            :class="{ 'is-selected': pkg.id === right, 'is-left': pkg.id === left }"
            :disabled="pkg.id === left"
            @click="pickOpponent(pkg.id)"
          >
            {{ pkg.id }}
          </button>
        </div>
      </div>
    </div>

    <!-- Grouped Visual Metric Bars -->
    <div v-for="group in groups" :key="group.title" class="dm-group">
      <h2 class="dm-group-title">{{ group.title }}</h2>
      <div class="dm-metric-grid">
        <div v-for="m in group.metrics" :key="m.key" class="dm-metric-card">
          <div class="dm-metric-head">
            <div>
              <h3 class="dm-metric-label">{{ m.label }}</h3>
              <span class="dm-metric-hint">
                {{ m.higherIsBetter ? 'Higher is better' : 'Lower is better' }}
              </span>
            </div>
            <span
              class="dm-delta-badge"
              :class="{ 'has-win': getWinner(m) === 'left' || getWinner(m) === 'right' }"
            >
              {{ formatDelta(m) }}
            </span>
          </div>

          <div class="dm-bars">
            <!-- Package A Bar -->
            <div class="dm-bar-row">
              <div class="dm-bar-meta">
                <span class="dm-bar-pkg" :class="{ 'is-winner': getWinner(m) === 'left' }">
                  <span class="dm-dot is-a" aria-hidden="true"></span>
                  {{ left }}
                </span>
                <span class="dm-bar-val" :class="{ 'is-winner': getWinner(m) === 'left' }">
                  {{ formatNumber(m.leftValue) }}
                  <span v-if="m.unit && m.leftValue != null" class="dm-unit">{{ m.unit }}</span>
                  <span v-if="m.leftSub" class="dm-sub">· {{ m.leftSub }}</span>
                </span>
              </div>
              <div class="dm-track">
                <div
                  class="dm-fill"
                  :class="getWinner(m) === 'left' ? 'is-win' : 'is-base'"
                  :style="{ width: barWidth(m.leftValue, m.rightValue) }"
                ></div>
              </div>
            </div>

            <!-- Package B Bar -->
            <div class="dm-bar-row">
              <div class="dm-bar-meta">
                <span class="dm-bar-pkg" :class="{ 'is-winner': getWinner(m) === 'right' }">
                  <span class="dm-dot is-b" aria-hidden="true"></span>
                  {{ right }}
                </span>
                <span class="dm-bar-val" :class="{ 'is-winner': getWinner(m) === 'right' }">
                  {{ formatNumber(m.rightValue) }}
                  <span v-if="m.unit && m.rightValue != null" class="dm-unit">{{ m.unit }}</span>
                  <span v-if="m.rightSub" class="dm-sub">· {{ m.rightSub }}</span>
                </span>
              </div>
              <div class="dm-track">
                <div
                  class="dm-fill"
                  :class="getWinner(m) === 'right' ? 'is-win' : 'is-base'"
                  :style="{ width: barWidth(m.rightValue, m.leftValue) }"
                ></div>
              </div>
            </div>
          </div>
        </div>
      </div>
    </div>
  </div>
</template>

<style scoped>
.dm-cmp {
  display: flex;
  flex-direction: column;
  gap: 32px;
}
.dm-bar-left {
  display: flex;
  align-items: center;
  gap: 8px;
}
.dm-context {
  color: var(--vp-c-text-3);
  font-size: 12px;
}
.dm-copy-btn {
  border: 1px solid var(--vp-c-divider);
  border-radius: 5px;
  background: var(--vp-c-bg-elv);
  color: var(--vp-c-text-2);
  padding: 4px 10px;
  font-size: 11px;
  font-weight: 600;
  cursor: pointer;
  transition: border-color 0.15s ease, color 0.15s ease;
}
.dm-copy-btn:hover {
  border-color: var(--vp-c-brand-1);
  color: var(--vp-c-brand-1);
}
.dm-matchup {
  display: grid;
  grid-template-columns: 1fr auto 1fr;
  align-items: center;
  gap: 16px;
  padding: 20px;
}
.dm-side {
  padding: 16px 18px;
  border: 1px solid var(--vp-c-divider);
  border-radius: 8px;
  background: var(--vp-c-bg);
  transition: border-color 0.15s ease;
}
.dm-side.is-leading {
  border-color: var(--vp-c-brand-1);
  background: var(--vp-c-brand-soft);
}
.dm-side-top {
  display: flex;
  align-items: center;
  gap: 8px;
  margin-bottom: 10px;
  font-size: 11px;
  font-family: ui-monospace, SFMono-Regular, Menlo, Monaco, Consolas, monospace;
}
.dm-side-tag {
  display: inline-flex;
  align-items: center;
  justify-content: center;
  width: 20px;
  height: 20px;
  border-radius: 4px;
  font-weight: 700;
  font-size: 11px;
}
.dm-side-tag.is-a {
  background: var(--vp-c-brand-1);
  color: var(--vp-c-bg);
}
.dm-side-tag.is-b {
  background: var(--vp-c-text-2);
  color: var(--vp-c-bg);
}
.dm-side-ver {
  color: var(--vp-c-text-3);
}
.dm-side-wins {
  margin-left: auto;
  color: var(--vp-c-text-2);
}
.dm-side-wins strong {
  color: var(--vp-c-text-1);
}
.dm-side-select-row {
  display: flex;
  align-items: center;
  gap: 8px;
}
.dm-side-select-row select {
  flex: 1;
  min-width: 0;
  padding: 8px 10px;
  border: 1px solid var(--vp-c-divider);
  border-radius: 6px;
  background: var(--vp-c-bg-elv);
  color: var(--vp-c-text-1);
  font-size: 16px;
  font-weight: 600;
  letter-spacing: -0.02em;
}
.dm-side-select-row select:focus {
  outline: none;
  border-color: var(--vp-c-brand-1);
}
.dm-side-link {
  display: inline-flex;
  align-items: center;
  justify-content: center;
  width: 34px;
  height: 34px;
  border: 1px solid var(--vp-c-divider);
  border-radius: 6px;
  background: var(--vp-c-bg-elv);
  color: var(--vp-c-text-2);
  text-decoration: none;
  font-size: 14px;
}
.dm-side-link:hover {
  border-color: var(--vp-c-brand-1);
  color: var(--vp-c-brand-1);
}
.dm-swap {
  width: 40px;
  height: 40px;
  border-radius: 999px;
  border: 1px solid var(--vp-c-divider);
  background: var(--vp-c-bg-elv);
  color: var(--vp-c-text-1);
  font-size: 16px;
  cursor: pointer;
  transition: border-color 0.15s ease, color 0.15s ease, background 0.15s ease;
}
.dm-swap:hover {
  border-color: var(--vp-c-brand-1);
  color: var(--vp-c-brand-1);
  background: var(--vp-c-brand-soft);
}
.dm-verdict-bar {
  display: flex;
  flex-wrap: wrap;
  align-items: center;
  justify-content: space-between;
  gap: 12px 20px;
  padding: 14px 20px;
  border-top: 1px solid var(--vp-c-divider);
  background: var(--vp-c-bg-soft);
}
.dm-verdict {
  margin: 0;
  font-size: 14px;
  font-weight: 500;
  color: var(--vp-c-text-1);
}
.dm-quick-chips {
  display: flex;
  flex-wrap: wrap;
  align-items: center;
  gap: 6px;
}
.dm-chips-label {
  font-size: 11px;
  font-family: ui-monospace, SFMono-Regular, Menlo, Monaco, Consolas, monospace;
  color: var(--vp-c-text-3);
  margin-right: 2px;
}
.dm-chip {
  padding: 4px 10px;
  border-radius: 999px;
  border: 1px solid var(--vp-c-divider);
  background: var(--vp-c-bg-elv);
  color: var(--vp-c-text-2);
  font-size: 12px;
  cursor: pointer;
  transition: border-color 0.15s ease, color 0.15s ease, background 0.15s ease;
}
.dm-chip:hover:not(:disabled) {
  border-color: var(--vp-c-brand-1);
  color: var(--vp-c-brand-1);
}
.dm-chip.is-selected {
  border-color: var(--vp-c-brand-1);
  background: var(--vp-c-brand-soft);
  color: var(--vp-c-brand-1);
  font-weight: 600;
}
.dm-chip:disabled {
  opacity: 0.4;
  cursor: default;
}

.dm-group {
  display: flex;
  flex-direction: column;
  gap: 14px;
}
.dm-group-title {
  margin: 0;
  font-size: 11px;
  font-weight: 700;
  letter-spacing: 0.12em;
  text-transform: uppercase;
  color: var(--vp-c-text-3);
}
.dm-metric-grid {
  display: grid;
  grid-template-columns: repeat(2, minmax(0, 1fr));
  gap: 14px;
}
.dm-metric-card {
  padding: 18px 20px;
  border: 1px solid var(--vp-c-divider);
  border-radius: 10px;
  background: var(--vp-c-bg-elv);
  display: flex;
  flex-direction: column;
  gap: 14px;
}
.dm-metric-head {
  display: flex;
  align-items: flex-start;
  justify-content: space-between;
  gap: 12px;
}
.dm-metric-label {
  margin: 0;
  font-size: 15px;
  font-weight: 600;
  letter-spacing: -0.015em;
  color: var(--vp-c-text-1);
}
.dm-metric-hint {
  font-size: 11px;
  color: var(--vp-c-text-3);
}
.dm-delta-badge {
  flex-shrink: 0;
  padding: 3px 9px;
  border-radius: 999px;
  font-size: 11px;
  font-weight: 600;
  color: var(--vp-c-text-3);
  background: var(--vp-c-bg-soft);
  white-space: nowrap;
}
.dm-delta-badge.has-win {
  color: var(--vp-c-brand-1);
  background: var(--vp-c-brand-soft);
}
.dm-bars {
  display: flex;
  flex-direction: column;
  gap: 11px;
}
.dm-bar-row {
  display: flex;
  flex-direction: column;
  gap: 5px;
}
.dm-bar-meta {
  display: flex;
  align-items: baseline;
  justify-content: space-between;
  gap: 10px;
  font-size: 13px;
  font-variant-numeric: tabular-nums;
}
.dm-bar-pkg {
  display: inline-flex;
  align-items: center;
  gap: 6px;
  color: var(--vp-c-text-2);
  font-weight: 500;
}
.dm-bar-val {
  color: var(--vp-c-text-2);
  text-align: right;
}
.dm-bar-pkg.is-winner,
.dm-bar-val.is-winner {
  color: var(--vp-c-text-1);
  font-weight: 600;
}
.dm-dot {
  width: 6px;
  height: 6px;
  border-radius: 50%;
}
.dm-dot.is-a {
  background: var(--vp-c-brand-1);
}
.dm-dot.is-b {
  background: var(--vp-c-text-3);
}
.dm-unit {
  font-size: 11px;
  color: var(--vp-c-text-3);
  margin-left: 2px;
  font-weight: 400;
}
.dm-sub {
  font-size: 11px;
  color: var(--vp-c-text-3);
  margin-left: 4px;
  font-weight: 400;
}
.dm-track {
  width: 100%;
  height: 7px;
  border-radius: 999px;
  background: var(--vp-c-bg-alt);
  overflow: hidden;
}
.dm-fill {
  height: 100%;
  border-radius: 999px;
  transition: width 0.25s ease;
}
.dm-fill.is-win {
  background: var(--vp-c-brand-1);
}
.dm-fill.is-base {
  background: var(--vp-c-text-3);
  opacity: 0.45;
}

@media (max-width: 767px) {
  .dm-matchup {
    grid-template-columns: 1fr;
  }
  .dm-swap {
    justify-self: center;
    transform: rotate(90deg);
  }
  .dm-metric-grid {
    grid-template-columns: 1fr;
  }
}
</style>
