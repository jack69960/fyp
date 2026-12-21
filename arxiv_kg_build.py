import arxiv
import json
import argparse
import time
from datetime import datetime, timedelta, timezone
from pathlib import Path
from collections import Counter
from tqdm import tqdm

TOPICS = {
    # ==================== 1. On-Policy Distillation ====================
    "opd": [
        'all:"on-policy distillation"',
        'all:"online policy distillation"',
        'all:"on-policy knowledge distillation"',
        'all:"policy distillation"',
        'all:OPD AND all:distillation',
        'all:"sequence-level distillation"',
        'all:"generalized knowledge distillation"',
        'all:"knowledge distillation" AND all:"reinforcement learning"',
        'all:"self-distillation" AND (all:LLM OR all:reasoning)',
        'all:"teacher-student" AND all:"distillation" AND all:LLM',
        'all:"distillation" AND all:"chain-of-thought"',
    ],

    # ==================== 2. Test-Time Compute ====================
    "test_time_compute": [
        'all:"test-time compute"',
        'all:"test time scaling"',
        'all:"inference-time scaling"',
        'all:"inference scaling laws"',
        'all:"test-time adaptation"',
        'all:"test-time training"',
        'all:"reasoning scaling"',
        'all:"chain-of-thought scaling"',
        'all:"self-consistency" AND all:LLM',
        'all:"best-of-n" AND all:LLM',
        'all:"majority voting" AND all:reasoning',
        'all:"process reward model"',
        'all:"verifier" AND all:"reasoning" AND all:LLM',
        'all:"MCTS" AND all:"language model"',
        'all:"search" AND all:"reasoning" AND all:LLM',
    ],

    # ==================== 3. Mixture of Experts ====================
    "moe": [
        'all:"mixture of experts"',
        'all:"mixture-of-experts"',
        'all:"sparse mixture of experts"',
        'all:"sparse MoE"',
        'all:"soft MoE"',
        'all:"fine-grained MoE"',
        'all:MoE AND (all:language OR all:LLM OR all:transformer)',
        'all:"expert routing"',
        'all:"expert choice" AND all:transformer',
        'all:"load balancing" AND all:MoE',
        'all:"MoE" AND all:"efficient inference"',
        'all:"MoE" AND all:"scaling law"',
    ],

    # ==================== 4. LLM Agents ====================
    "llm_agents": [
        'all:"LLM agent"',
        'all:"language agent"',
        'all:"language model agent"',
        'all:"agentic" AND (all:LLM OR all:"language model")',
        'all:"tool-use" AND all:LLM',
        'all:"function calling" AND all:LLM',
        'all:ReAct AND all:agent',
        'all:"multi-agent" AND all:LLM',
        'all:"computer use" AND all:agent',
        'all:"web agent" AND all:LLM',
        'all:"code agent" AND all:LLM',
        'all:"planning" AND all:"LLM agent"',
        'all:"memory" AND all:"LLM agent"',
        'all:"reflection" AND all:"LLM agent"',
    ],

    # ==================== 5. Multimodal LLM ====================
    "multimodal_llm": [
        'all:"vision-language model"',
        'all:"multimodal LLM"',
        'all:"multimodal large language model"',
        'all:"visual instruction tuning"',
        'all:"vision-language-action"',
        'all:"VLA model"',
        'all:"video LLM"',
        'all:VLM AND all:reasoning',
        'all:"image-text" AND all:"reasoning"',
        'all:"multimodal reasoning"',
    ],

    # ==================== 6. RAG and Long Context ====================
    "rag_long_context": [
        'all:"retrieval-augmented generation"',
        'all:"retrieval augmented generation"',
        'all:RAG AND (all:LLM OR all:"language model")',
        'all:"long context" AND all:LLM',
        'all:"context extension"',
        'all:"long-context reasoning"',
        'all:"needle in a haystack" AND all:LLM',
        'all:"KV cache" AND all:efficient',
        'all:"speculative decoding"',
        'all:"context compression" AND all:LLM',
    ],

    # ==================== 7. Alignment and RLHF ====================
    "alignment_rlhf": [
        'all:"RLHF" AND all:LLM',
        'all:"reinforcement learning from human feedback"',
        'all:"DPO" AND all:alignment',
        'all:"direct preference optimization"',
        'all:"constitutional AI"',
        'all:"RLVR"',
        'all:"GRPO" AND all:reasoning',
        'all:"alignment" AND all:"language model"',
        'all:"reward model" AND all:LLM',
        'all:"jailbreak" AND all:LLM',
        'all:"safety alignment" AND all:LLM',
    ],

    # ==================== 8. Efficient LLM ====================
    "efficient_llm": [
        'all:"parameter-efficient fine-tuning"',
        'all:"LoRA" AND all:LLM',
        'all:"QLoRA"',
        'all:"quantization" AND all:LLM',
        'all:"post-training quantization"',
        'all:"KV cache compression"',
        'all:"flash attention"',
        'all:"sparse attention" AND all:LLM',
        'all:"distillation" AND all:"efficient inference"',
        'all:"pruning" AND all:LLM',
    ],
}

# Defaults can be overridden from the command line, for example:
#   python arxiv_kg_build.py --per-topic 150 --days 1825
#   python arxiv_kg_build.py --topics opd,moe --per-topic 200
#   python arxiv_kg_build.py --days 0              (no time limit at all)
MAX_RESULTS_PER_TOPIC = 100     # papers per topic (30 in the shipped run)
DAYS_BACK = 900                # last N days of submissions; 0 = no limit
BASE_DIR = Path(__file__).resolve().parent
OUTPUT_DIR = BASE_DIR / "data" / "arxiv_raw"
OUTPUT_DIR.mkdir(parents=True, exist_ok=True)

# Rate limiting — arXiv asks for no more than one request every 3 seconds.
PAGE_SIZE = 25                  # results per API request
DELAY_SECONDS = 5.0             # delay between API requests
SLEEP_BETWEEN_TOPICS = 10       # wait between topics
SAVE_AFTER_EACH_TOPIC = True    # a crash on topic 6 still keeps topics 1-5
# ============================================================

def build_query(keywords):
    keyword_part = " OR ".join(f"({k})" for k in keywords)
    category_part = "(cat:cs.LG OR cat:cs.AI OR cat:cs.CL OR cat:cs.CV OR cat:stat.ML)"
    return f"({keyword_part}) AND {category_part}"

def fetch_papers(topic_name, keywords, max_results, days_back):
    print(f"\nFetching topic: {topic_name} (target {max_results} papers) ...")
    query = build_query(keywords)
    print(f"Query: {query[:120]}...")

    cutoff = None
    if days_back:
        cutoff = datetime.now(timezone.utc) - timedelta(days=days_back)
        print(f"  Keeping papers published since {cutoff.strftime('%Y-%m-%d')}")

    search = arxiv.Search(
        query=query,
        max_results=max_results,
        sort_by=arxiv.SortCriterion.SubmittedDate,
        sort_order=arxiv.SortOrder.Descending
    )

    client = arxiv.Client(
        page_size=PAGE_SIZE,
        delay_seconds=DELAY_SECONDS,
        num_retries=10
    )

    papers = []
    # Initialize progress bar
    pbar = tqdm(total=max_results, desc=f"Fetching {topic_name}", unit="papers", ncols=100)

    try:
        for result in client.results(search):
            pbar.update(1)

            # Results are sorted newest first, so the first old paper ends this topic
            if cutoff is not None and result.published < cutoff:
                print(f"\n  Reached time cutoff ({cutoff.strftime('%Y-%m-%d')}), stopping early for {topic_name}.")
                break

            # Isolate per-paper parsing errors
            try:
                paper = {
                    "arxiv_id": result.get_short_id(),
                    "title": result.title.strip().replace("\n", " "),
                    "abstract": result.summary.strip().replace("\n", " "),
                    "authors": [a.name for a in result.authors],
                    "published": result.published.isoformat(),
                    "categories": result.categories,
                    "primary_category": result.primary_category,
                    "pdf_url": result.pdf_url,
                    "topic": topic_name,
                }
                papers.append(paper)
            except Exception as parse_e:
                print(f"\n  [Parse Warning] Skipping paper {getattr(result, 'entry_id', 'unknown')}: {parse_e}")
                continue

            if len(papers) >= max_results:
                break

    except Exception as e:
        print(f"\n  [Fetch Interrupted] Exception: {e}")
        print(f"  Collected {len(papers)} papers so far, will save and continue to next topic.")
    finally:
        pbar.close()

    print(f"-> Topic {topic_name} done, fetched {len(papers)} papers")
    return papers


def parse_args(argv=None):
    parser = argparse.ArgumentParser(
        description="Fetch arXiv papers for the knowledge graph.",
        formatter_class=argparse.ArgumentDefaultsHelpFormatter,
    )
    parser.add_argument("--per-topic", type=int, default=MAX_RESULTS_PER_TOPIC,
                        help="papers per topic")
    parser.add_argument("--days", type=int, default=DAYS_BACK,
                        help="only papers from the last N days; 0 = no limit")
    parser.add_argument("--topics", default="",
                        help="comma separated subset of topics, e.g. opd,moe")
    parser.add_argument("--out", default="",
                        help="output file name inside data/arxiv_raw")
    return parser.parse_args(argv)


def main(argv=None):
    args = parse_args(argv)

    wanted = [t.strip() for t in args.topics.split(",") if t.strip()]
    unknown = [t for t in wanted if t not in TOPICS]
    if unknown:
        raise SystemExit(f"Unknown topic(s): {', '.join(unknown)}\nAvailable: {', '.join(TOPICS)}")
    topics = {t: TOPICS[t] for t in wanted} if wanted else dict(TOPICS)

    if args.per_topic < 1:
        raise SystemExit("--per-topic must be at least 1")
    days_back = None if args.days in (0, -1) else args.days

    requests = -(-args.per_topic // PAGE_SIZE)
    estimate_min = len(topics) * (requests * DELAY_SECONDS + SLEEP_BETWEEN_TOPICS) / 60
    print(f"Topics: {len(topics)}, target {args.per_topic} papers each "
          f"= {len(topics) * args.per_topic} before de-duplication")
    print(f"Time window: {'no limit' if days_back is None else f'last {days_back} days'}")
    print(f"Estimated runtime: about {estimate_min:.0f} min (arXiv rate limit)")

    timestamp = datetime.now().strftime("%Y%m%d_%H%M")
    output_file = OUTPUT_DIR / (args.out or f"papers_{timestamp}.json")

    all_papers, seen_ids = [], set()

    def save():
        with open(output_file, "w", encoding="utf-8") as f:
            json.dump(all_papers, f, ensure_ascii=False, indent=2)

    for i, (topic_name, keywords) in enumerate(topics.items(), 1):
        papers = fetch_papers(topic_name, keywords, args.per_topic, days_back)

        new = 0
        for p in papers:
            if p["arxiv_id"] not in seen_ids:
                seen_ids.add(p["arxiv_id"])
                all_papers.append(p)
                new += 1
        print(f"  {new} new unique papers ({len(papers) - new} already seen in earlier topics)")

        if SAVE_AFTER_EACH_TOPIC:
            save()
            print(f"  Progress saved: {len(all_papers)} papers in {output_file}")

        if i < len(topics):
            print(f"Waiting {SLEEP_BETWEEN_TOPICS} seconds before next topic...")
            time.sleep(SLEEP_BETWEEN_TOPICS)

    save()

    print("\n" + "=" * 50)
    print(f"All done! Total unique papers fetched: {len(all_papers)}")
    print(f"Saved to: {output_file}")
    print("=" * 50)

    topic_count = Counter([p["topic"] for p in all_papers])
    print("\nPapers per topic:")
    for t, c in topic_count.most_common():
        print(f"  {t}: {c}")

    if all_papers:
        years = Counter(p["published"][:4] for p in all_papers)
        print("\nPapers per year:")
        for y, c in sorted(years.items()):
            print(f"  {y}: {c}")
        print(f"\nPublication range: {min(p['published'] for p in all_papers)[:10]}"
              f" .. {max(p['published'] for p in all_papers)[:10]}")

    target = len(topics) * args.per_topic
    if len(all_papers) < target:
        thin = [t for t in topics if topic_count.get(t, 0) < args.per_topic]
        print(f"\nNote: asked for {target} papers, got {len(all_papers)} unique. "
              f"The difference comes from duplicates across topics and keyword coverage.")
        if thin:
            print("Below target: " + ", ".join(thin))
            print("Widen those topics' keyword lists, or raise --days to include older papers.")


if __name__ == "__main__":
    main()