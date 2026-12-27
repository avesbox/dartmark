// @ts-expect-error VitePress data loaders expose a generated `data` export at build time.
import { data as charts } from '../benchmarks/charts.data'

export type HttpScenario = {
	id: string;
	name: string;
	description?: string;
	method?: string;
	endpoint?: string;
	expectedStatus?: number;
	disableKeepAlive?: boolean;
}

type HttpResult = {
	framework: string;
	isBaseline?: boolean;
	vsBaselinePct?: number | null;
	scenario?: string;
	scenarioName?: string;
	method?: string;
	endpoint: string;
	coldStartMs: number;
	rps: number;
	p50: number;
	p95: number;
	p99: number;
	errors: number;
	concurrency: number;
	durationSeconds: number;
	latency: number;
	requests: number;
	version: string;
	cpu: string;
	logicalProcessors: number;
	system: string;
	memoryUsedBytes: number;
	avgMemoryUsedBytes?: number;
	idleMemoryBytes?: number;
	memory: string;
	rpsPercentage: number;
	stability: number;
	size: number;
	throughput: number;
	cpuUtilization: number;
}

type HttpBenchmarks = {
	id: string;
	results: HttpResult[];
	scenarios?: HttpScenario[];
	baselineFramework?: string;
	date: string;
	dart: string;
	cpu?: string;
	memory?: string;
	system?: string;
	packages: HttpPackage[]
}

export type ValidationPackage = {
	name: string
	version: string
	description: string
	publisher: string
	publisherUrl: string
	repository: string
	homepage: string
	features: {
		title: string
		description: string
	}[]
}

export type HttpPackage = {
	framework: string
	baseline?: boolean
	version: string
	description: string
	publisher: string
	publisherUrl: string
	repository: string
	homepage: string
	features: {
		title: string
		description: string
	}[]
}

type ValidationBenchmarks = {
	id: string;
	results: ValidationResult[];
	date: string;
	dart: string;
	cpu: string;
	system: string;
	memory: string;
	packages: ValidationPackage[]
}

type ValidationResult = {
	package: string;
	benchmarks: {
		name: string;
		warningMessage: string | null;
		avgScore: number;
		avgScorePerSecond: number;
		stdDevPercentage: number;
		stdDev: number;
		best: boolean;
		differenceFromBest: number;
		worst: boolean;
		avgTime: number;
		minTime: number;
		maxTime: number;
		p75Time: number;
		p95Time: number;
		p99Time: number;
		p999Time: number;
		avgScorePercentage: number;
	}[];
	version: string;
}

export type ReactivityPackage = {
	name: string
	baseline?: boolean
	paradigm?: string
	version: string
	description: string
	publisher: string
	publisherUrl: string
	repository: string
	homepage: string
	features: {
		title: string
		description: string
	}[]
}

export type ReactivityCaseEntry = {
	name: string;
	glitchFree?: boolean;
	warningMessage?: string | null;
	avgScore: number;
	vsBaselinePct?: number | null;
	stdDevPercentage: number;
	stdDev: number;
	avgTime: number;
	minTime: number;
	maxTime: number;
	p50Time: number;
	p75Time: number;
	p95Time: number;
	p99Time: number;
	avgScorePercentage?: number;
}

export type ReactivityResult = {
	package: string;
	paradigm?: string;
	isBaseline?: boolean;
	version: string;
	memoryUsedBytes?: number;
	avgMemoryUsedBytes?: number;
	size?: number;
	benchmarks: ReactivityCaseEntry[];
}

type ReactivityBenchmarks = {
	id: string;
	results: ReactivityResult[];
	baselinePackage?: string;
	date: string;
	dart: string;
	cpu: string;
	system: string;
	memory: string;
	packages: ReactivityPackage[];
}

export class Mapper {
    static #instance: Mapper;

	readonly backendBenchmarks: HttpBenchmarks | undefined = charts.filter((benchmark: any) => benchmark.id === 'http')?.[0];
	readonly validationBenchmarks: ValidationBenchmarks | undefined = charts.filter((benchmark: any) => benchmark.id === 'validation')?.[0];
	readonly reactivityBenchmarks: ReactivityBenchmarks | undefined = charts.filter((benchmark: any) => benchmark.id === 'reactivity')?.[0];

    private constructor() {}

    public static get instance(): Mapper {
        if (!Mapper.#instance) {
            Mapper.#instance = new Mapper();
        }

        return Mapper.#instance;
    }

	public getBenchmarksForValidation() {
		const results = this.validationBenchmarks?.results || [];
		const sortedResults = [...results].sort(
			(a, b) => (b.benchmarks[0]?.avgScore ?? 0) - (a.benchmarks[0]?.avgScore ?? 0),
		);
		const topScore = sortedResults[0]?.benchmarks[0]?.avgScore ?? 0;
		for (let i = 0; i < sortedResults.length; i++) {
			const bench = sortedResults[i].benchmarks[0];
			if (bench) {
				bench.avgScorePercentage = topScore > 0 ? (bench.avgScore / topScore) * 100 : 0;
			}
		}
		return sortedResults.slice(0, 6);
	}

    /**
     * Finally, any singleton can define some business logic, which can be
     * executed on its instance.
     */
	public getBaselineFrameworkId(): string {
		if (this.backendBenchmarks?.baselineFramework) {
			return this.backendBenchmarks.baselineFramework;
		}
		const marked = this.backendBenchmarks?.packages?.find((p) => p.baseline)?.framework;
		if (marked) return marked;
		const hasDartIo = this.backendBenchmarks?.results?.some((r) => r.framework === 'dart_io');
		return hasDartIo ? 'dart_io' : '';
	}

	public isBaselineFramework(framework: string): boolean {
		const baselineId = this.getBaselineFrameworkId();
		return baselineId !== '' && framework === baselineId;
	}

	public getFrameworkPackages(): HttpPackage[] {
		return (this.backendBenchmarks?.packages || []).filter(
			(p) => !p.baseline && !this.isBaselineFramework(p.framework),
		);
	}

	public getBaselineResult(concurrency?: number, scenario?: string): HttpResult | undefined {
		const baselineId = this.getBaselineFrameworkId();
		if (!baselineId) return undefined;
		const results = this.backendBenchmarks?.results || [];
		return results.find(
			(r) =>
				(r.isBaseline || r.framework === baselineId) &&
				(concurrency == null || r.concurrency === concurrency) &&
				(scenario == null || r.scenario == null || r.scenario === scenario),
		);
	}

	public computeVsBaselinePct(result: HttpResult): number | null {
		if (this.isBaselineFramework(result.framework) || result.isBaseline) {
			return 0;
		}
		if (typeof result.vsBaselinePct === 'number' && Number.isFinite(result.vsBaselinePct)) {
			return result.vsBaselinePct;
		}
		const base = this.getBaselineResult(result.concurrency, result.scenario);
		if (!base || !base.rps || base.rps <= 0) return null;
		return Number((((result.rps - base.rps) / base.rps) * 100).toFixed(2));
	}

	public getAvailableHttpScenarios(): HttpScenario[] {
		const configured = this.backendBenchmarks?.scenarios;
		if (configured && configured.length > 0) return configured;
		const seen = new Map<string, HttpScenario>();
		for (const r of this.backendBenchmarks?.results || []) {
			if (!r.scenario || seen.has(r.scenario)) continue;
			seen.set(r.scenario, { id: r.scenario, name: r.scenarioName ?? r.scenario });
		}
		return [...seen.values()];
	}

	public getAvailableHttpConcurrencies() {
		const results = this.backendBenchmarks?.results || [];
		return [...new Set(results.map((result) => result.concurrency))].sort((a, b) => a - b);
	}

	public getBenchmarksForBackend(concurrency?: number, scenario?: string) {
		const allResults = this.backendBenchmarks?.results || [];
		const scenarios = this.getAvailableHttpScenarios();
		const resolvedScenario = scenario ?? scenarios[0]?.id;
		const resolvedConcurrency = concurrency ?? this.getAvailableHttpConcurrencies()[0];
		const results = allResults.filter((result) => {
			if (result.isBaseline || this.isBaselineFramework(result.framework)) {
				return false;
			}
			if (resolvedScenario != null && result.scenario != null && result.scenario !== resolvedScenario) {
				return false;
			}
			if (resolvedConcurrency != null && result.concurrency !== resolvedConcurrency) {
				return false;
			}
			return true;
		});
		const sortedResults = [...results]
			.sort((a, b) => b.rps - a.rps)
			.map((r) => ({ ...r, vsBaselinePct: this.computeVsBaselinePct(r) }));
		for (let i = 0; i < sortedResults.length; i++) {
			sortedResults[i].rpsPercentage = sortedResults[0]?.rps > 0
				? (sortedResults[i].rps / sortedResults[0].rps) * 100
				: 0;
		}
		return sortedResults.slice(0, 6);
    }

	public getReactivityBaselineId(): string {
		if (this.reactivityBenchmarks?.baselinePackage) {
			return this.reactivityBenchmarks.baselinePackage;
		}
		const marked = this.reactivityBenchmarks?.packages?.find((p) => p.baseline)?.name;
		if (marked) return marked;
		const hasNative = this.reactivityBenchmarks?.results?.some((r) => r.package === 'dart_native');
		return hasNative ? 'dart_native' : '';
	}

	public isReactivityBaseline(name: string): boolean {
		const id = this.getReactivityBaselineId();
		return id !== '' && name === id;
	}

	public getReactivityPackages(): ReactivityPackage[] {
		return (this.reactivityBenchmarks?.packages || []).filter(
			(p) => !p.baseline && !this.isReactivityBaseline(p.name),
		);
	}

	public getReactivityBaselineResult(): ReactivityResult | undefined {
		const id = this.getReactivityBaselineId();
		if (!id) return undefined;
		return (this.reactivityBenchmarks?.results || []).find(
			(r) => r.isBaseline || r.package === id,
		);
	}

	public computeReactivityVsBaselinePct(result: ReactivityResult, caseName: string): number | null {
		if (result.isBaseline || this.isReactivityBaseline(result.package)) return 0;
		const entry = result.benchmarks.find((b) => b.name === caseName);
		if (!entry) return null;
		if (typeof entry.vsBaselinePct === 'number' && Number.isFinite(entry.vsBaselinePct)) {
			return entry.vsBaselinePct;
		}
		const baseEntry = this.getReactivityBaselineResult()?.benchmarks.find((b) => b.name === caseName);
		if (!baseEntry || baseEntry.avgScore <= 0) return null;
		return Number((((entry.avgScore - baseEntry.avgScore) / baseEntry.avgScore) * 100).toFixed(2));
	}

	public getBenchmarksForReactivity(caseName = 'diamond_100') {
		const results = (this.reactivityBenchmarks?.results || []).filter(
			(r) => !r.isBaseline && !this.isReactivityBaseline(r.package),
		);
		const scoreOf = (r: ReactivityResult) =>
			r.benchmarks.find((b) => b.name === caseName)?.avgScore ?? r.benchmarks[0]?.avgScore ?? 0;
		const sorted = [...results].sort((a, b) => scoreOf(b) - scoreOf(a));
		const topScore = sorted[0] ? scoreOf(sorted[0]) : 0;
		return sorted.slice(0, 6).map((r) => {
			const entry = r.benchmarks.find((b) => b.name === caseName) ?? r.benchmarks[0];
			return {
				...r,
				activeCase: entry
					? {
						...entry,
						vsBaselinePct: this.computeReactivityVsBaselinePct(r, entry.name),
						avgScorePercentage: topScore > 0 ? (entry.avgScore / topScore) * 100 : 0,
					}
					: undefined,
			};
		});
	}
}