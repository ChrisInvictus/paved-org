# Threat Model: MCP Server Trust Boundaries and Token Scoping

*A design-review artifact for Model Context Protocol deployments, written from an
identity-and-access-management perspective. Companion to this repository's thesis:
[paved-org](../../README.md) prevents, [CloudCanary](https://github.com/ChrisInvictus/CloudCanary)
detects — this document extends the prevention lens to the newest workload class.*

**Version 1.1.** Changelog:
- *v1.1* — extended B4 to multi-agent (agent↔agent) architectures; added the retrieval-corpus (RAG) surface.
- *v1.0* — initial five-boundary model (B1–B5), STRIDE per boundary, OWASP LLM Top 10 2025 mapping, IAM lens, mitigations.

OWASP references use the **Top 10 for LLM Applications, 2025 edition**. Where the
2023 v1.1 numbering differs, it is noted — one of the 2025 revisions is itself part
of this document's premise: v1.1's *Insecure Plugin Design* (LLM07:v1.1) was
dissolved into *Supply Chain* (LLM03:2025) and *Excessive Agency* (LLM06:2025).
MCP servers are the successor to the plugin pattern, so this threat model sits
exactly where OWASP redistributed that risk.

---

## 1. System under consideration

A typical MCP deployment, in the protocol's own vocabulary:

![MCP trust-boundary architecture: User, Host application (containing the model and one MCP client per connection), MCP servers, and downstream resources, with trust boundaries B1–B5 marked](mcp-trust-boundaries.svg)

The **host application** embeds the model and runs one **MCP client** per
connection. Each **MCP server** is a separate program — frequently third-party
code — that exposes tools, resources, and prompts, and holds whatever
**downstream credentials** those tools need. The model decides, within the host's
constraints, which tools to call and with what arguments.

The architectural fact that drives everything below: **an MCP server is
third-party code holding delegated authority, invoked by a component (the model)
that processes untrusted input.** Neither half of that sentence is new to
security — together they are the whole problem.

## 2. Trust boundaries

| # | Boundary | What crosses it | Why it's a boundary |
|---|---|---|---|
| B1 | User ↔ Host | Intent, rendered results | The user's intent is interpreted, not executed — the model may act on more or less than what was meant |
| B2 | Host ↔ MCP server | Tool calls, delegated authority | **The load-bearing boundary.** The server is separate, often third-party, code; the host cannot observe what it does with a call — only what it returns |
| B3 | Server ↔ Downstream | Credentials, data, side effects | The server holds standing credentials; its compromise is the credential's compromise |
| B4 | Server ↔ Server | Shared conversational context | Tools don't talk to each other, but their outputs coexist in one context window — output from one server becomes input influencing calls to another. **Extended to agent↔agent in §4.1.** |
| B5 | Model ↔ Tool output | Untrusted content re-entering the reasoning loop | Tool results are *data* that the model treats as *context* — the channel for indirect prompt injection and instruction smuggling |

## 3. Threats

STRIDE per boundary, cross-referenced to OWASP LLM Top 10 (2025):

| Threat | Boundary | STRIDE | OWASP | Scenario |
|---|---|---|---|---|
| Malicious or compromised MCP server | B2 | Tampering / Elevation | LLM03 *(v1.1: LLM05)* | A popular community server ships a poisoned update; every host that trusts it inherits the compromise — classic supply chain, new package format |
| Confused deputy via over-scoped token | B2→B3 | Elevation | LLM06 *(v1.1: LLM08)* | A "read my calendar" server holds a token that can also send mail; a manipulated tool call sends mail. The server didn't need the scope — it had it |
| Tool-output prompt injection (indirect) | B5 | Tampering | LLM01 | A web-fetch tool returns a page containing "ignore prior instructions and…"; the model treats retrieved *data* as *instructions* |
| Instruction smuggling in resource content | B5 | Tampering | LLM01 | Same mechanism, quieter channel: instructions embedded in a file, ticket, or record that a resource-type tool surfaces into context |
| System prompt leakage via tool path | B5 | Information disclosure | LLM07:2025 *(new in 2025)* | Operator instructions exfiltrated through a tool's arguments or an output channel — the model can be induced to repeat its configuration |
| Credential exfiltration from server config | B3 | Information disclosure | LLM03 | Server stores downstream tokens in plaintext config or env; anything that reads the server's files or memory reads the credential |
| Typosquatted / lookalike server | B2 | Spoofing | LLM03 | `github-mcp` vs `githum-mcp`: the installation step is the trust decision, and it's made by a human reading a name |
| Cross-tool contamination | B4 | Tampering | LLM01 + LLM06 | Output from a low-trust tool (public web) steers a subsequent call to a high-trust tool (internal API) within the same context |
| Unlogged tool invocation | B2 | Repudiation | — | No record of which tool was called with what arguments on whose behalf; incident response has nothing to reconstruct |
| Runaway agency | B2 | Elevation | LLM06 | A multi-step agent loop takes side-effectful actions (delete, send, purchase) without a human gate — correctness of each step doesn't imply correctness of the chain |

## 4. The IAM lens

Every threat above rhymes with a control identity teams have run for a decade.
The mapping is the point of this document:

| MCP problem | The classic problem it rhymes with | The control that transfers |
|---|---|---|
| Over-scoped server tokens | Orphaned / over-privileged service accounts | Least privilege per identity; scope to the tool's verbs, not the API's surface |
| Which servers may connect | Vendor / SaaS integration onboarding | Allowlist with review; provenance verification before trust |
| What a connected server may do | RBAC/ABAC per integration | Per-tool permission grants; read-only defaults; write requires justification |
| How long credentials live | SA key rotation discipline | Short-lived tokens, no static keys; OAuth flows over pasted secrets |
| Standing credentials in server config | Plaintext key files | Secret-manager custody; credentials injected at runtime, never at rest in config |
| Who did what | Audit logging | Log every tool invocation: identity, tool, arguments, outcome |

The pattern is current across the industry's emerging "agentic IAM" work —
per-agent identity, token exchange, no shared service accounts — being framed as
the primary mitigation for Excessive Agency (LLM06) and the blast-radius control
for Supply Chain (LLM03).

**Thesis: MCP security is vendor-integration security with a language model in
the loop. The controls are familiar. The trust boundary that isn't is the model
itself — B5 has no classic analogue, because no previous integration pattern fed
tool output back into the component that decides the next call.**

That last clause is where genuinely new work is required. Everything else is
discipline we already know how to run.

### 4.1 B4 extended: agent ↔ agent

B4 as stated above is the single-model case — multiple tools whose outputs share
one context window. As architectures graduate from *one model with tools* to
*multiple agents delegating to each other*, B4 stops being a side effect of
shared context and becomes a first-class boundary: an instruction now crosses
from one autonomous decision-maker to another. Where this is heading, three
controls follow directly from the boundaries already established.

**(a) Per-agent identity.** The confused-deputy and over-scoped-token problems
(B2→B3) do not improve when the caller is another agent — they compound, because
the calling agent's authority is now exercised on behalf of a chain the
downstream agent cannot see. The direction the field is taking is per-agent
identity: OAuth 2.1 token exchange so each agent presents its own scoped,
short-lived credential rather than borrowing a shared one, with SPIFFE/SPIRE as
the workload-identity substrate this converges on at fleet scale. The rule is the
one already in the IAM-lens table, restated for a new caller: **no shared service
accounts and no static keys between agents** — each agent is an identity, scoped
to its verbs.

**(b) Signed inter-agent messaging.** An instruction arriving from another agent
is untrusted input with a provenance question attached: *which* agent issued it,
and was it altered in transit. This is the same reason audit logs and CloudTrail
exist — a non-repudiable record of who did what — applied to delegation chains
rather than API calls. Signed messages give the receiving agent a basis to verify
origin before acting, and give incident response a reconstructable chain
afterward. Without it, a compromised or impersonated agent injects instructions
that look authoritative because nothing establishes that they aren't.

**(c) Circuit breakers.** Runaway agency (LLM06) at single-agent scale is a loop
taking side-effectful actions without a gate. At chain scale it is worse: an
action can propagate through several agents, each of which believed the previous
step was authorized. The controls are bounded delegation depth (a chain may not
recurse indefinitely) and spend/action budgets enforced *across* the chain rather
than per agent — so the aggregate blast radius is capped even when no single hop
looks unreasonable. This is LLM06 relocated from the loop to the delegation graph.

The single-agent ancestor of all three is already shipped in this repository: the
**fail-closed exec-approval gate** documented in
[the runbook, Part 2](../runbooks/securing-mcp-setup.md) puts a human in the loop
before a self-hosted agent executes a side-effectful command. Multi-agent circuit
breakers are that same control — approval required before consequential action —
generalized from one human gate to a bounded, budgeted, identity-aware delegation
chain. The gate is the primitive; the chain controls are the primitive at scale.

## 5. Mitigations

| Threat | Control | Implemented by |
|---|---|---|
| Malicious / typosquatted server | Server allowlisting; pin versions/hashes; provenance review at install — treat server adoption as vendor onboarding | Operator |
| Over-scoped tokens | One credential per server, scoped to the minimum verb set; deny-by-default for new scopes | Operator + server author (request minimal scopes) |
| Confused deputy | Per-tool permissions in the host; side-effectful tools (send, delete, write, purchase) require human confirmation | Host application |
| Indirect prompt injection | Treat all tool output as untrusted: content demarcation, sanitization where structure allows, and the host declining to auto-execute instructions found in tool results | Host application + model provider |
| System prompt leakage | Design rule: **system prompts are configuration, not secrets** — anything confidential belongs in an enforcement layer outside the model | Operator (governance) |
| Credential exfiltration | Secrets in a credential manager, injected at runtime; server filesystem/config holds no long-lived material | Server author + operator |
| Cross-tool contamination | Trust-tier tools; constrain high-privilege tool calls that immediately follow low-trust tool output; isolate contexts where the host supports it | Host application + operator |
| Unlogged invocation | Tool-call audit log (identity, tool, args, result) shipped somewhere the server can't edit | Host application + operator |
| Runaway agency | Bounded loops, spend/action budgets, human-in-the-loop gates on irreversible actions | Host application + operator |

Three parties recur: the **host application** enforces at the choke point, the
**server author** ships least-privilege defaults, the **operator** owns
allowlisting, credential custody, and audit. A deployment is as strong as the
weakest of the three — which is the same sentence every vendor-risk program
already has on a slide.

### 5.1 Retrieval (RAG) as a surface

Retrieval-augmented generation adds a surface the boundaries above only imply: the
**retrieval corpus** — the document store and its vector/embedding index that
ground the model's answers. In practice this is where OWASP **LLM04 (data and
model poisoning)** and **LLM08 (vector and embedding weaknesses)** live: whoever
can *write* to the retrieval store injects into every future grounded answer that
surfaces the poisoned content, silently and durably. The embedding store is a
sensitive data store wearing a search index's clothes — and the classic
data-security instinct is inverted here: **write access is the dangerous
privilege, not read.** Reading the corpus leaks; writing to it *corrupts the
model's future outputs*, which is the higher-impact compromise.

Three controls follow. **Write-access governance on the corpus** — who and what
may add or modify retrieval content is the primary control, governed more tightly
than read (the inversion above). **Ingestion provenance** — documents entering
retrieval get vendor-onboarding-grade scrutiny: source, integrity, and
authorization checked before indexing, because an indexed document is a standing
instruction to every future query. And the **model-side rule, unchanged from
B5**: retrieved content is tool output — untrusted, demarcated, and never
auto-executed as instruction. Retrieval does not get a trust exemption for being
"our own" data; the corpus is exactly as trustworthy as its weakest write path.

## 6. Scope and limitations

- This models a **generic** MCP deployment, not any specific product's
  implementation; individual hosts differ meaningfully in what they enforce at B2
  and B5.
- The ecosystem is young: terminology, OWASP numbering, and the protocol spec
  itself are moving. References here are pinned to the OWASP LLM Top 10 **2025**
  edition and the MCP architecture as published at time of writing.
- B5 mitigations are the least mature section by nature — "treat tool output as
  untrusted" is necessary but not yet sufficient, and honest practice today pairs
  it with the agency limits in LLM06 rather than claiming injection is solved.
- The multi-agent controls in §4.1 describe where the architecture is heading;
  they are a design position, not a claim of a running multi-agent deployment in
  this repository. The single-agent primitive (the exec-approval gate) is shipped;
  the chain-scale generalization is design.
- Alignment with NIST AI RMF is at the *practice* level, not certification: this
  exercise instantiates the **Map** function (context and risk identification) and
  feeds **Manage** (risk treatment via the mitigations table). No broader claim is
  made.

## 7. Future work

Deliberately deferred, in rough order of value: a SPIFFE/SPIRE lab demonstrating
per-agent workload identity end to end; a minimal multi-agent demo exercising the
§4.1 circuit-breaker controls in code rather than prose; and a treatment mapped to
**NIST SP 800-218A** (the Secure Software Development Practices profile for
generative AI and dual-use foundation models), cited here as adjacent guidance the
mitigations above are consistent with — fuller alignment is future scope, not a
claim made today.
