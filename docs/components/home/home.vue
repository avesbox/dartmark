<script setup>
import CommunitySection from './community_section.vue'
import HttpBenchResults from './http_bench_results.vue'
import ValidationBenchResults from './validation_bench_results.vue'
import ReactivityBenchResults from './reactivity_bench_results.vue'
</script>

<template>
  <div class="dm-shell">
    <CommunitySection />
    <HttpBenchResults />
    <ValidationBenchResults />
    <ReactivityBenchResults />
  </div>
</template>
