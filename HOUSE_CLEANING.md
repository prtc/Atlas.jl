# House Cleaning Protocol

> **Historical document (November 2025).** The Julia code described here was written without being able to run the original Fortran. Its tests checked self-consistency only, so words like "validated" or "Fortran-exact" in this text describe goals, not results. That code was removed on 2026-12-28 and is kept in git under the tag `november-2025-draft`. Current status: [README](README.md).

*Quality assurance for documentation and implementation work*

**Purpose**: After rapid documentation or implementation work, pause to review with "fresh eyes" and ensure quality, consistency, and completeness.

**When to use**: After completing major documentation deliverables, deep dives, implementation milestones, or multi-hour work sessions. Think of this as a "code review" for both documentation AND code.

**Scope**: Project-wide protocol (archaeology + implementation phases)

**Created**: 2025-11-08 (Phase 2B post-completion review)

---

## Core Context (Read This First)

### What is this project?

**ATLAS Suite Mission**: Migrating 487K lines of Fortran 77 stellar atmosphere modeling code (ATLAS12, SYNTHE, and related tools) to Pure Julia.

**Project Status** (as of 2025-11-15): Phase 5 Foundation Complete
- **Archaeology Phases 1-4**: ✅ Complete (58 documents, 54,500 lines)
- **Phase 5 Implementation**: ✅ Steps 1-5 Complete (20 Julia modules, 1100+ tests passing)
- **Phase 6 Archaeology**: ✅ Complete (ATLAS9 + ODF documentation)

**Key navigation files**:
- `DOCUMENTATION_INDEX.md` (root) - Master index for ALL project documents
- `MISSION.md` (root) - Project roadmap and task tracking
- `docs/archaeology/SYNTHESIS_INDEX.md` - Synthesis document tracking (archaeology-specific)
- `docs/archaeology/DEEP_DIVES/00_INDEX.md` - Deep dive navigation guide
- `src/Synthe/src/` - Julia implementation (Steps 1-5 complete)
- `test/synthe/` - Comprehensive test suite (1100+ tests passing)

### Why house cleaning matters

Fast documentation OR implementation work can create:

**Documentation issues**:
- **Inconsistencies**: Document A says X, Document B says Y
- **Unresolved references**: "See Section 5" but Section 5 says "TODO"
- **Missed connections**: Deep dive answers a question from earlier but no cross-reference
- **Redundancy**: Same information repeated in multiple places
- **Stale TODOs**: Questions that were answered but flags not updated

**Implementation issues**:
- **Documentation lag**: Docs describe old design, code has evolved
- **Test count drift**: MISSION.md says "201 tests" but actually 1100+ tests passing
- **Missing cross-references**: Julia module implemented but archaeology docs not linked
- **Status mismatches**: Index says "In Progress", actual status is "Complete"
- **Outdated metrics**: Line counts, file counts, statistics become stale

House cleaning finds and fixes these issues before they confuse future readers/developers (including Paula and future-you).

---

## House Cleaning Tasks

### Task 1: Cross-Reference Opportunities

**Goal**: Connect related information across documents.

**What to look for**:
- Deep dives that answer questions from ARCHITECTURE_INSIGHTS.md
- Code examples mentioned abstractly in one doc, detailed in another
- Decision points that were resolved through analysis
- Risk assessments that were addressed through investigation

**How to do it**:
1. Read ARCHITECTURE_INSIGHTS.md and note questions/flags
2. Search DEEP_DIVES/ for answers to those questions
3. Add bidirectional links: "See Deep Dive 02" ↔ "This answers Section V.4"

**Example from 2025-11-08 house cleaning**:
```markdown
# Before (ARCHITECTURE_INSIGHTS.md Section VI.1)
**Example 1 - Voigt Profile Calculation**:
- Magic constants (5.0, 10.0) - what if these are changed?
**Mitigation**:
- [ ] Obtain original Humlicek 1982 paper

# After
**Example 1 - Voigt Profile Calculation**:
- Magic constants (5.0, 10.0) - what if these are changed?
**✅ ANALYZED** - See `docs/archaeology/DEEP_DIVES/01_VOIGT_PROFILE.md`:
- Identified 4-regime piecewise algorithm with 13 undocumented magic constants
**Mitigation**:
- [x] ~~Obtain paper~~ → Actually uses DIFFERENT algorithm (see Deep Dive 01)
```

---

### Task 2: Resolve TODOs and Flags

**Goal**: Update flags that are no longer accurate.

**What to look for**:
- `TODO`, `FIXME`, `⚠️`, `📋`, `🚧` markers
- Questions followed by "Decision needed"
- "Unknown" or "Need to investigate" statements
- Mitigation checklists with incomplete items

**How to do it**:
1. Grep for flag patterns: `grep -r "TODO\|⚠️\|📋\|Decision needed" docs/`
2. For each flag, ask: "Was this answered in later work?"
3. Update flags to reflect current knowledge
4. Use strikethrough for obsolete items: `~~old text~~`

**Example from 2025-11-08 house cleaning**:
```markdown
# Before
📋 **Decision needed**: Float64 everywhere or match Fortran precision?

# After
✅ **Decision V.4 RESOLVED** (from Deep Dive 02):
**Mixed precision strategy**:
- Populations: Float64 REQUIRED (no compromise)
- Voigt profiles: Float32 acceptable
```

---

### Task 3: Consistency Check

**Goal**: Ensure all documents tell the same story.

**What to look for**:
- Conflicting statements (e.g., one doc says "57 COMMON blocks", another says "50+")
- Line counts that don't match (e.g., CENSUS vs ARCHITECTURE_DETAILS)
- Different descriptions of the same subroutine
- Terminology inconsistencies (e.g., "opacity sampling" vs "line-by-line")

**How to do it**:
1. Pick a key fact (e.g., "ATLAS12 has 57 COMMON blocks")
2. Search for all mentions across docs: `grep -r "COMMON block" docs/`
3. Verify they agree or have valid reasons to differ
4. Update to use consistent terminology

**Example checks**:
- Does MISSION.md Phase 2 summary match actual deliverables?
- Do line counts in different docs match CONSOLIDATED_LINE_COUNTS.csv?
- Do COMMON block counts agree across ARCHITECTURE_DETAILS and ARCHITECTURE_INSIGHTS?
- Are subroutine names spelled consistently?

---

### Task 4: Pruning and Clarity

**Goal**: Remove redundancy, improve clarity.

**What to look for**:
- Information repeated verbatim in multiple docs (consolidate or link)
- Overly verbose explanations (can we tighten?)
- Unclear antecedents ("this" referring to what?)
- Section headings that don't match content

**How to do it**:
1. Read sections out loud (or carefully)
2. Ask: "Would this confuse a reader encountering it fresh?"
3. Remove redundant text, add clarifying parentheticals
4. Consider: "Could I explain this to Paula in 1-2 sentences?"

**Examples**:
- If Deep Dive 02 explains Saha-Boltzmann in detail, ARCHITECTURE_INSIGHTS can just link to it
- If a section says "as mentioned above" - verify the reference is clear
- If using acronyms (OS, ODF, RT) - define on first use or link to glossary

---

### Task 5: Synthesis Opportunities

**Goal**: Summarize key insights at strategic points.

**What to look for**:
- Multiple related findings that could be summarized
- Patterns across deep dives (e.g., "precision is critical everywhere")
- Tables that could track progress (e.g., "Which risks analyzed?")
- Executive summaries that are now outdated

**How to do it**:
1. After completing several deep dives, add a progress summary
2. Update executive summaries to reflect new findings
3. Create tracking tables for systematic work (risk analysis, decisions, etc.)

**Example from 2025-11-08 house cleaning**:
```markdown
# Added to ARCHITECTURE_INSIGHTS.md Section II.1
| Subroutine | ATLAS9 | ATLAS12 | ... | Analysis |
|------------|--------|---------|-----|----------|
| POPS       | ✓      | ✓       | ... | ✅ Deep Dive 02 |
| TABVOIGT   | -      | ✓       | ... | ✅ Deep Dive 01 |
```

---

### Task 6: Multi-Phase Analysis Validation

**Goal**: Ensure consistency across sequential analysis phases.

**What to look for**:
- Multi-phase analyses (e.g., atlas7v Phases 1→2→3→4) where later conclusions depend on earlier findings
- Dependency chains that span multiple documents
- Migration estimates that should be consistent across documents
- Transitive closures (e.g., "7 direct deps → 32 total deps")

**How to do it**:
1. Identify analysis sequences (Phase 1 discovery → Phase 2 structure → Phase 3 dependencies → Phase 4 deep dive)
2. Verify later phases correctly reference earlier findings
3. Check that dependency counts are consistent (e.g., Phase 1 identifies 13 deps, Phase 3 expands to 32)
4. Validate migration timeline estimates across summary docs and index

**Example from 2025-11-09 atlas7v analysis**:
- Phase 1: Identified 13 unique dependencies (7 in atlas7v, 6 elsewhere)
- Phase 2: Located 7 atlas7v subroutines needed by SYNTHE
- Phase 3: Traced 7 → 32 subroutines via transitive closure
- Phase 4: Deep dive on 4 critical subroutines with 12-13 week migration estimate

**Validation checks**:
- Does Phase 3 count (32 subs) include all Phase 2 targets (7 subs)? ✓
- Does Phase 4 migration estimate (12-13 weeks) appear in SYNTHE summary? ✓
- Are line counts consistent (Phase 2: ~10,500 lines = 61% of 17,336)? ✓

---

### Task 7: Summary Document Updates

**Goal**: Ensure high-level summaries reflect detailed analysis.

**What to look for**:
- Summary documents (e.g., SYNTHE_DEEP_DIVE_SUMMARY.md) that should reference new deep dives
- Index documents that track completion status
- Timeline estimates that appear in multiple places
- Dependency graphs that need updating

**How to do it**:
1. List all summary/index documents (00_INDEX.md, *_SUMMARY.md, BRIEFING.md)
2. For each new deep dive or analysis phase, check if summary is updated
3. Verify completion percentages and status markers
4. Update "Grand Total" statistics (line counts, analysis time, etc.)

**Example from 2025-11-09**:
- Updated 00_INDEX.md to include SYNTHE deep dives (08-12) and atlas7v phases (1-4)
- Added statistics: 13,911 lines total, 23 hours analysis time
- Updated completion status: 12 deep dives + 4 atlas7v phases = Phase 2B complete

---

### Task 8: Status Table Updates

**Goal**: Keep progress tracking accurate.

**What to look for**:
- Decision tables with outdated "Pending Paula" markers
- Risk priority tables without "analyzed" status
- Phase completion summaries that don't match reality
- Roadmap checklists with stale items

**How to do it**:
1. Find all status/progress tables
2. Update based on work completed since last review
3. Add "Status" or "Progress" columns if missing
4. Use emojis consistently: ✅ Complete, 🔲 Pending, ⚠️ Blocked

**Example tables to check**:
- MISSION.md phase task lists
- ARCHITECTURE_INSIGHTS.md Section V.10 (Decision Priority)
- ARCHITECTURE_INSIGHTS.md Section VI.7 (High-Risk Code Sections)
- Any "TODO" or milestone tracking tables

---

### Task 9: Merge Conflict Detection (CRITICAL PRE-FLIGHT)

**Goal**: Detect and resolve unresolved merge conflicts BEFORE other house cleaning tasks.

**Why this is critical**: Unresolved conflict markers (`<<<<<<<`, `=======`, `>>>>>>>`) corrupt documentation and must be fixed immediately.

**How to do it**:
1. **FIRST THING**: Search for conflict markers:
   ```bash
   grep -r "<<<<<<\|>>>>>>>\|=======" docs/
   ```
2. If found, **STOP** and resolve conflicts before continuing
3. For each conflict:
   - Read both versions (HEAD vs incoming branch)
   - Keep the more comprehensive/accurate version
   - If both have value, merge manually
   - Remove ALL conflict markers
4. Verify resolution: re-run grep to confirm no markers remain

**Common causes**:
- Merging branches with concurrent work
- Incomplete merge resolution
- Git operations interrupted mid-merge

**Example from 2025-11-09**:
- Found 3 unresolved conflicts in 00_INDEX.md after big merge
- HEAD version was more comprehensive in all cases
- Removed 152 lines of duplicate/conflicting content
- Critical fix: document was malformed without this

---

### Task 10: Manuscript/PDF Processing Updates

**Goal**: Keep processing status and cross-references current for academic papers and manuals.

**What to look for**:
- Progress tracking files (e.g., `docs/archaeology/papers/PROCESSING_STATUS.md`)
- PDF processing checklists with unmarked completed items
- Key findings that should link to architecture/decision documents
- Opportunities to synthesize across multiple related papers

**How to do it**:
1. **Update progress tracking**:
   - Mark processed PDFs with checkboxes ✅
   - Update counts (e.g., "3 of 12 papers processed")
   - Add one-line summaries of key findings

2. **Cross-reference strategy** (manuscript → code docs):
   - Decision points in code docs → Background sections in papers
   - Architecture sections → User guides and manuals
   - Risk discussions → Practical porting experiences from papers
   - **Always bidirectional**: If A links to B, B should mention A

3. **Synthesis triggers** - Create synthesis documents when:
   - 3-5 related papers have been processed
   - Recurring themes emerge across documents
   - Papers answer questions from earlier analysis
   - Before pausing work or handing off to another instance

**Example synthesis opportunities**:
- After processing 3 opacity papers → Create "Opacity Methods Synthesis"
- After processing Kurucz user guides → Create "Workflow Best Practices"
- After processing porting papers → Update "Migration Risk Assessment"

**Example from manuscript sprint** (suggested by previous instance):
- Processed 4 PDFs about line data and SYNTHE
- Added cross-references from SYNTHE_DEEP_DIVE_SUMMARY to paper backgrounds
- Created synthesis linking Jauregi 2005 (SYNTHE guide) to Deep Dive 12 (line readers)
- Updated ARCHITECTURE_INSIGHTS Decision V.7 with line database details from Kurucz 2016

---

### Task 11: Synthesis Index Maintenance

**Goal**: Track synthesis documents to avoid duplication and identify gaps.

**Why this matters**: As the project grows, we create synthesis documents that combine multiple sources. Without tracking, we risk:
- Creating duplicate synthesis on the same topic
- Missing synthesis opportunities when we have enough source material
- Losing track of which papers/analyses fed into each synthesis
- Unclear handoff between instances

**What to track**:
- Synthesis document name and location
- Source documents (papers, deep dives, analyses)
- Date created and instance that created it
- Topics covered (keywords/tags)
- Related synthesis documents

**How to do it**:
1. Create/update `docs/archaeology/SYNTHESIS_INDEX.md` (if doesn't exist)
2. Add entry for each synthesis document:
   ```markdown
   ### SYNTHE_DEEP_DIVE_SUMMARY.md
   **Created**: 2025-11-09 (Phase 2B)
   **Sources**: DD08-12 (5 SYNTHE deep dives), Atlas7v Phase 1-4
   **Topics**: SYNTHE pipeline, migration roadmap, line readers, binary I/O
   **Related**: PHYSICS_PIPELINE_SYNTHE.md, ATLAS7V_PHASE4_CRITICAL_DEEP_DIVE.md
   **Status**: Complete - ready for implementation
   ```
3. Update existing entries when new sources are added
4. Flag potential synthesis opportunities (3+ related sources not yet synthesized)

**Synthesis opportunity triggers**:
- 3+ deep dives on related topics → Consider thematic synthesis
- 3+ papers on same subject → Create literature review synthesis
- Sequential analysis phases (like Atlas7v 1-4) → Create summary document
- Before major phase transitions → Create completion synthesis

**Example index structure**:
```markdown
# Synthesis Index

## Active Synthesis Documents
- PHYSICS_PIPELINE_ATLAS12.md - Physics synthesis (7 deep dives)
- PHYSICS_PIPELINE_SYNTHE.md - Physics synthesis (5 deep dives + papers)
- SYNTHE_DEEP_DIVE_SUMMARY.md - Migration roadmap (5 deep dives + Atlas7v)

## Potential Synthesis Opportunities
- Binary I/O synthesis: DD04 (ATLAS12) + DD09 (SYNTHE) + format papers
- Opacity synthesis: DD03 + DD10 + opacity papers (Kurucz, Castelli)
- Precision analysis: DD01, DD02, DD03, DD05 → "Numerical Precision Guide"

## Source→Synthesis Mapping
See detailed tracking below for which sources fed into which synthesis...
```

---

### Task 12: Implementation-Documentation Sync (Phase 5+)

**Goal**: Ensure implementation status matches documentation claims

**What to look for**:
- MISSION.md implementation status vs actual code state
- DOCUMENTATION_INDEX.md module counts vs actual src/ directory
- Test counts in docs vs actual test suite
- Line count estimates vs measured reality
- "In Progress" vs "Complete" status mismatches

**How to do it**:
1. Read MISSION.md Phase 5 section - note claimed status
2. Count actual Julia modules: `ls src/Synthe/src/*.jl | wc -l`
3. Run tests and count: actual passing tests vs documented counts
4. Check DOCUMENTATION_INDEX.md statistics match reality
5. Update any drift discovered

**Example from 2025-11-15**:
- MISSION.md showed "Days 1-4 complete, 157 tests"
- Reality: Steps 1-5 complete, 1100+ tests passing
- Fixed: Updated MISSION.md with complete status

---

### Task 13: Source Code → Documentation Cross-References

**Goal**: Link implemented Julia modules back to their archaeology sources

**What to look for**:
- Julia modules in src/Synthe/src/ that implement deep dive algorithms
- Deep dives that now have working Julia implementations
- SYNTHESIS_INDEX.md "Deep Dives → Synthesis" mappings
- Missing bidirectional links (code → docs and docs → code)

**How to do it**:
1. List all src/Synthe/src/*.jl files
2. For each module, identify source deep dive(s)
3. Update SYNTHESIS_INDEX.md with implementation references
4. Add comments in Julia code referencing archaeology docs
5. Update deep dive docs with "✅ IMPLEMENTED" status where appropriate

**Example from 2025-11-15**:
- Added "(implemented)" tags to Deep Dives → Synthesis mapping
- Cross-referenced voigt.jl ← DD01, populations.jl ← DD02+DD10, etc.
- Source code mapping shows archaeology → working Julia code

---

### Task 14: Test Coverage Verification

**Goal**: Ensure test claims match reality

**What to look for**:
- Claimed test counts in documentation
- Actual test files and test counts
- "100% coverage" claims vs actual module coverage
- Test status (passing/failing) vs documentation claims

**How to do it**:
1. Grep documentation for test count claims: `grep -r "tests passing" docs/ MISSION.md`
2. Run Julia test suite and count actual tests
3. Check for untested modules
4. Update documentation with accurate counts
5. Flag any coverage gaps discovered

**Example patterns**:
- "201 tests passing" (Step 1) - verify with `julia test/synthe/test_*.jl`
- "1100+ tests passing" (Steps 1-5) - count total across all test files
- "100% coverage" - ensure all modules have corresponding test files

---

### Task 15: Index Synchronization

**Goal**: Ensure master indices reflect actual document state

**What to look for**:
- DOCUMENTATION_INDEX.md document counts vs actual files
- SYNTHESIS_INDEX.md synthesis doc counts vs reality
- Missing recently-created documents
- Stale line counts (>10% drift from reality)
- Orphaned references to moved/renamed files

**How to do it**:
1. Count actual documents: `find docs/ -name "*.md" | wc -l`
2. Compare to DOCUMENTATION_INDEX.md totals
3. Use `wc -l` to verify line counts for major documents
4. Update indices with accurate counts
5. Add any missing documents discovered

**Example from 2025-11-15**:
- DOCUMENTATION_INDEX.md showed 52 docs, actually 58
- Updated Phase 5 from "10 docs" to "15+ docs"
- Added Phase 5 Documentation section with 15 documents listed
- Updated grand totals: 56,665 → 66,500+ lines

---

## House Cleaning Checklist

Use this as a systematic walkthrough:

### Pre-flight (CRITICAL - Do First)
- [ ] **Merge conflicts**: Search for `<<<<<<<` markers, resolve immediately if found
- [ ] Read MISSION.md to understand current phase
- [ ] List all documents created since last house cleaning
- [ ] Note any major decisions or findings from recent work

### Systematic review (Documentation)
- [ ] **Cross-references**: Search for answered questions, add links
- [ ] **TODOs**: Grep for flags, update resolved items
- [ ] **Consistency**: Pick 5 key facts, verify across docs
- [ ] **Clarity**: Read 2-3 sections fresh, prune redundancy
- [ ] **Synthesis**: Add progress summaries, update executive summaries
- [ ] **Multi-phase validation**: Check sequential analysis consistency
- [ ] **Summary updates**: Update index and summary documents with new work
- [ ] **Status tables**: Update decision/risk/progress tracking tables
- [ ] **Manuscript processing** (if applicable): Update PDF processing status, add cross-references
- [ ] **Synthesis index**: Update SYNTHESIS_INDEX.md with new synthesis docs, flag opportunities

### Systematic review (Implementation - Phase 5+)
- [ ] **Implementation-documentation sync**: Verify claimed status matches actual code state
- [ ] **Source code cross-references**: Link Julia modules to archaeology docs
- [ ] **Test coverage verification**: Verify test count claims match reality
- [ ] **Index synchronization**: Ensure DOCUMENTATION_INDEX.md reflects actual files

### Commit and document
- [ ] Commit changes with descriptive message
- [ ] Update MISSION.md if deliverable counts changed
- [ ] Note any patterns/insights for future house cleaning sessions

---

## Tips for Effective House Cleaning

**Treat yourself as the reader**: Imagine you're encountering these docs for the first time. What would confuse you?

**Use grep liberally**: Search for keywords, section numbers, TODO patterns to find related content.

**Don't overthink**: If something is "good enough", move on. Perfect is the enemy of done.

**Time-box it**: Keep house cleaning sessions focused and efficient. Don't let this become another analysis paralysis trap. Most sessions complete in under an hour.

**Document patterns**: If you find the same type of issue repeatedly, note it here for future house cleaning sessions.

---

## Example House Cleaning Session (2025-11-08)

**Context**: Just completed Deep Dives 01 & 02 (~1,300 lines of analysis). Need to connect these findings back to earlier documents.

**Changes made**:
1. **Cross-references** (3 commits):
   - Added Deep Dive 01 & 02 references to ARCHITECTURE_INSIGHTS Section VI.1 (risk examples)
   - Linked precision discussions (Section I.4) to deep dive findings
   - Updated COMMON block validation (Section IV) with Deep Dive 02 confirmation

2. **TODOs resolved**:
   - Decision V.4 (Precision) → marked as RESOLVED
   - Section V.10 decision table → added status column
   - Section VI.7 risk table → added "Deep Dive" column showing progress

3. **Status updates**:
   - MISSION.md Phase 2 deliverables: 5 → 7 (added deep dives)
   - Section VI.8 pre-migration roadmap: checked off deep dive items
   - Decision summary: 1/10 → 5/10 resolved (with Paula's input)

4. **Synthesis**:
   - Added progress update to Executive Summary
   - Created analysis tracking column in shared subroutine table
   - Updated high-risk code sections with completion status

**Outcome**: Documents now have clear traceability from high-level questions to detailed analysis.

---

## Example House Cleaning Session (2025-11-09)

**Context**: Completed SYNTHE deep dives (08-12) and atlas7v dependency analysis (Phases 1-4). Need to update index, verify consistency across multi-phase analysis, and prepare for implementation planning phase.

**Changes made**:
1. **Protocol improvements** (2 commits):
   - Added Task 6: Multi-Phase Analysis Validation (atlas7v sequential phases)
   - Added Task 7: Summary Document Updates (index and summary tracking)
   - Updated house cleaning checklist with new tasks
   - Added example session documentation (2025-11-09)

2. **Index updates** (1 commit):
   - Updated 00_INDEX.md with SYNTHE deep dives (08-12) and atlas7v phases (1-4)
   - Added Quick Reference Tables for SYNTHE and atlas7v sections
   - Added detailed summaries for all 5 SYNTHE deep dives
   - Added atlas7v dependency analysis summary
   - Updated statistics: 13,911 lines, 23 hours, 16 documents
   - Added Phase 2B Completion Summary section
   - Updated Next Steps for Implementation Planning phase

3. **Multi-phase validation**:
   - Verified atlas7v dependency chain: 13 direct → 7 atlas7v → 32 total (with transitive closure)
   - Confirmed migration estimates consistent: 12-13 weeks (atlas7v) mentioned in both Phase 4 and SYNTHE summary
   - Validated line counts: 10,500 lines = 61% of 17,336 (atlas7v.for)

4. **Cross-references**:
   - Linked atlas7v Phase 4 analysis to Deep Dive 10 (xnfpelsyn uses POPS/KAPP)
   - Linked atlas7v JOSH to Deep Dive 08 (spectrv uses radiative transfer)
   - Connected atlas7v POPS to Deep Dive 02 (same algorithm, different context)

**Outcome**: Complete Phase 2B documentation ready for stakeholder review and implementation planning. All 16 documents have consistent statistics, cross-references, and migration estimates.

---

## Example House Cleaning Session (2025-11-09 - Merge Conflict Resolution)

**Context**: Just completed big merge between four previous instances. MISSION.md shows Phase 3 complete. Need to check for merge artifacts and statistical consistency.

**Changes made**:
1. **Critical merge conflict fix** (Task 9 - NEW):
   - Found 3 unresolved conflicts in 00_INDEX.md using grep
   - Conflicts in: SYNTHE DD08-12 summaries, Statistics section, Next Steps
   - Kept HEAD version (more comprehensive) in all cases
   - Removed 152 lines of duplicate/conflicting content

2. **Statistics corrections** (Task 3):
   - Measured actual line counts: `wc -l` on all files
   - Updated total: 18,231 lines (was 18,224)
   - Fixed breakdown: Deep dives 12,028 + Atlas7v 2,127 + Synthesis 4,076
   - Changed document count: 19 documents (was listed as 16)

3. **Multi-phase validation** (Task 6):
   - Verified Atlas7v dependency chain: 13 → 7 → 32 (consistent across all 4 phases)
   - Confirmed 10,500 lines = 61% of atlas7v.for in all phase documents

4. **Protocol improvements**:
   - Added Task 9: Merge Conflict Detection (critical pre-flight)
   - Added Task 10: Manuscript/PDF Processing (from previous instance suggestion)
   - Removed time estimates (user feedback: inaccurate and not helpful)
   - Updated checklist to prioritize merge conflict detection

**Outcome**: All merge conflicts resolved, statistics verified against actual files, protocol improved with lessons learned. Documentation now mathematically consistent and ready for use.

**Key lesson**: Always check for merge conflicts FIRST before doing other house cleaning tasks. Unresolved conflicts corrupt the entire document.

---

## Example Deep Clean Session (2025-11-09 - Synthesis Index Creation)

**Context**: User requested deep clean with newly added Task 11 (Synthesis Index Maintenance). No other sessions running - good time for thorough cleanup.

**Changes made**:
1. **Protocol improvements** (Task 11 added - v1.3):
   - Added comprehensive Synthesis Index Maintenance task
   - Documented synthesis triggers (3+ sources, phase transitions)
   - Added example index structure template
   - Updated checklist to include synthesis index

2. **Created SYNTHESIS_INDEX.md** (283 lines):
   - Cataloged 4 active synthesis documents
   - Mapped all 12 deep dives → synthesis relationships
   - Mapped Atlas7v phases 1-4 → synthesis documents
   - Tracked paper sources (SYNTHE_JAUREGI_2005.md)
   - Flagged 3 synthesis opportunities with priority levels

3. **Cross-reference updates**:
   - Added SYNTHESIS_INDEX.md to HOUSE_CLEANING.md key files list
   - Added to 00_INDEX.md synthesis documents section
   - Corrected SYNTHE summary line count (915 → 922, verified)
   - Updated "Phase 2B" → "Phase 3" throughout

4. **Consistency verification**:
   - Verified all line counts with `wc -l`
   - Confirmed 18,231 total lines across 19 documents
   - Validated synthesis doc counts match actual files

**Synthesis Opportunities Identified**:
- Binary I/O Guide (Medium priority, 500-800 lines estimated)
- Numerical Precision Guide (High priority, 400-600 lines estimated)
- Opacity Methods Synthesis (Medium-High, 700-1000 lines)

**Outcome**: Created systematic tracking for synthesis documents. Future instances can now:
- Check index BEFORE creating new synthesis (avoid duplication)
- Identify gaps where synthesis would add value
- Trace which sources fed into each synthesis
- Maintain bidirectional links

**Key lesson**: Synthesis index prevents duplicate work and identifies opportunities. Critical for multi-instance collaboration where different instances might tackle similar topics.

**Time**: Focused session, protocol-driven deep clean

---

## When NOT to House Clean

- **During rapid exploration**: Don't interrupt flow to fix cross-references
- **When under time pressure**: Finish the analysis first, clean later
- **For minor typos**: Small fixes don't need full house cleaning protocol

House cleaning is for **quality assurance after major work**, not micro-optimizing during active research.

---

**Version**: 1.4 (2025-11-15) - MAJOR UPDATE
**Location**: Moved from docs/archaeology/ to root (now project-wide protocol)

**Changes in v1.4** (Implementation Phase Extension):
- Moved to root directory (archaeology → archaeology + implementation)
- Updated "Core Context" with Phase 5 implementation status
- Added Tasks 12-15 for implementation-specific house cleaning:
  - Task 12: Implementation-Documentation Sync
  - Task 13: Source Code → Documentation Cross-References
  - Task 14: Test Coverage Verification
  - Task 15: Index Synchronization
- Updated "Why house cleaning matters" with implementation issues
- Split checklist into Documentation + Implementation sections
- Updated navigation files (DOCUMENTATION_INDEX.md is now master index)

**Changes in v1.3**:
- Added Task 11: Synthesis Index Maintenance (track synthesis docs, avoid duplication)
- Added synthesis opportunity triggers to protocol
- Updated checklist to include synthesis index maintenance

**Changes in v1.2**:
- Removed time estimates (inaccurate and not helpful)
- Added Task 9: Merge Conflict Detection (critical pre-flight check)
- Added Task 10: Manuscript/PDF Processing (academic papers, manuals)

**Next review**: When Phase 6+ implementation begins or new implementation patterns emerge
