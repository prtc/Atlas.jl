# Atlas.jl

## Preserving Robert Kurucz's Scientific Legacy

This project was born from a sense of urgency. [Robert Kurucz (1938-2025)](https://www.nature.com/articles/s41550-025-02535-5) spent decades developing stellar atmosphere modeling codes and making them freely available to the astronomical community. His passing in March 2025 made preservation of these scientifically important tools timely. This project continues his spirit of openness while modernizing the codes for future researchers.

---

## What is the ATLAS Suite?

The ATLAS Suite is a collection of Fortran programs for stellar atmosphere modeling and synthetic spectrum synthesis, developed primarily by Robert Kurucz with contributions from late Fiorella Castelli, John Lester, M. Stift, Piercarlo Bonifacio, Luca Sbordone, among others. These codes have been foundational tools in astronomy for decades, used to:

- Compute stellar atmosphere models (ATLAS9, ATLAS12)
- Synthesize high-resolution stellar spectra (SYNTHE)
- Calculate opacity distributions and line profiles
- Model thousands of atomic and molecular transitions

The suite represents approximately **487,000 lines of Fortran 77 code** spanning nearly 50 years of development (1970s-2020s). Much of the code has never been formally documented, and its computational approaches contain implicit knowledge about stellar physics that could be lost.

---

## Project Status (December 2026)

**The map.** In 2025 we took a census of 231 Fortran files from the Kurucz and Castelli distributions and documented how the main codes work:
- in depth: **ATLAS12**, the **SYNTHE** pipeline (its line readers, `xnfpelsyn`, `synthe`, `spectrv` and the broadening programs) and the **atlas7v** library they share;
- more briefly: **ATLAS9** and the opacity distribution functions (ODFs).

The result is in [`docs/archaeology/`](docs/archaeology/). It was written by reading the code, not by running it. Use it as a map, not as an authority: each part is checked against the Fortran when we port it, and corrected when it is wrong.

**The draft we retired.** In November 2025 we also wrote about 9,500 lines of Julia for SYNTHE, in an environment where the original Fortran could not be compiled. Its tests passed, but they only compared the code with itself. When we could finally run the Fortran, the draft did not hold up. We removed it, and kept it in git under the tag `november-2025-draft`. It taught us the rule we follow now: **no Julia physics is written before a reference exists, produced by the original Fortran.**

**What is alive.** The `Atlas` package, started again from zero in September 2026:

| part | state |
|---|---|
| ATLAS9 and ATLAS12 model atmospheres | reads and writes; ATLAS12 models come back identical, byte by byte (4,268 models checked) |
| abundances: Kurucz cards and human-readable recipes | reads and writes; checked against ATLAS12's own reader |
| `gfall` atomic line list | reads and writes; air and vacuum wavelengths as in SYNTHE |
| SYNTHE fluxes (`.flx.gz`) | reads and writes |
| Voigt profile | two versions: Kurucz's own, and an accurate one |
| spectral synthesis (SYNTHE) | next: the Sun, 5000–5250 Å |
| model atmospheres (ATLAS12) | after that |

It cannot compute a spectrum or a model yet. If you need one today, see [Korg.jl](https://github.com/ajwheeler/Korg.jl) (Wheeler et al. [2023](https://ui.adsabs.harvard.edu/abs/2023AJ....165...68W), [2024](https://ui.adsabs.harvard.edu/abs/2024AJ....167...83W)) for spectral synthesis in Julia, or pyKurucz ([Kim & Ting 2026](https://arxiv.org/abs/2603.11693)) for ATLAS12 and SYNTHE in Python.

To try what exists (Julia 1.12):

```julia
# in a clone of this repository, started with: julia --project=.
using Pkg; Pkg.instantiate()
using Atlas

sun  = read_mod("test/reference/sun/sun.mod")      # an ATLAS12 model
flux = read_flx("test/reference/sun/sun.flx.gz")   # its SYNTHE flux
card = read_kurucz_card("test/data/abundances/abund_feh-1.30.txt")
describe(card)                                     # the abundances, in every scale
```

---

## Methodology: Human-AI Collaboration

This project is an experiment in scientific software preservation through human-AI collaboration.

- **Paula Coelho** (astrophysicist, Universidade de São Paulo) brings some twenty years of using these codes, the scientific questions, and the judgment of what matters and what is good enough. She answers for the results.
- **Claude** (Anthropic) reads the Fortran, writes the Julia and the tests, and proposes explanations. Several Claude sessions take part: some think with Paula, others build one piece at a time and report back.
- **Marcos Diaz** (astrophysicist, Universidade de São Paulo) is our physics consultant when we get stuck, and our outside reader: someone we trust who looks at the work from a distance, because the two of us are too involved in it.

What makes it work is that **each checks the other**. Claude makes mistakes in the same confident voice as when it is right, and Paula notices when an answer does not fit. Claude reads five thousand lines of log without getting tired, and finds what nobody thought to ask. When we disagree, the original Fortran is the judge.

We are writing a paper about this collaboration and what it found.

---

## Funding & Acknowledgments

This work currently runs on:
- Paula's personal Claude Pro subscription
- Anthropic's [Claude Team plan for scientists](https://claude.com/programs/team-plan-for-scientists)

The code archaeology of 2025 was made possible by a $250 credit from Anthropic for Claude Code on the web (research preview). We are grateful for the credit that got this project started. Future phases may depend on additional computational resources, through research credits or traditional grant funding.

---

## Open Science Commitment

This project is fully open source, honoring Robert Kurucz's lifelong practice of making his codes freely available. All documentation, analysis and Julia code are, or will be, publicly accessible.

We believe in transparency about both process and product:
- Code archaeology findings are documented in detail
- Decision-making rationale is captured in project documents
- The human-AI collaboration process itself is visible in commit history and documentation
- Challenges and uncertainties are acknowledged openly

---

## License

ATLAS Suite in Julia is licensed under the BSD 3-Clause License. See the [LICENSE](LICENSE) file for details. We've chosen BSD 3-Clause to maximize accessibility while providing clear legal terms, following modern open science best practices.

---

## Repository Structure (abridged)

```
Atlas.jl/
├── src/                      # the Atlas package: Data, Physics, Synthe, Atlas12
├── test/                     # tests, and the Fortran references they compare with
│   ├── fortran_drivers/      # small programs that run one original routine each
│   └── reference/            # what the Fortran answered
├── docs/archaeology/         # how the original codes work (2025)
├── docs/journal/             # working journal
├── chronicles/               # stories from the collaboration
├── upstream/castelli/        # Castelli's versions of the Fortran codes, with documentation
└── upstream/kurucz/          # Kurucz's original Fortran codes
```

Documents from 2025 that describe the retired draft are kept as a record, with a note at the top.

---

## Future Vision

The long-term goal is a modern Julia implementation of the ATLAS suite that:
- Preserves the scientific accuracy of the original codes
- Provides clear documentation of the physics and algorithms
- Offers improved performance through modern language features
- Remains open source and accessible to the community

While building a large grid of models and spectra with the original codes ([Coelho et al. 2026](https://arxiv.org/abs/2612.18935)), we learned something else the hard way: these codes can fail in silence. They may finish without an error and hand you a model that looks fine and is not. Three ideas now guide the design:
- **Fail loud.** What went wrong has a name and a reason. A calculation that did not converge is not a model.
- **Check itself.** Verification lives in the code, not in the memory of the user.
- **The same question, the same answer.** A model depends on its parameters, not on the model you happened to start from.

A mode that reproduces the original behaviour stays available, so that every difference can be measured.

The timeline and scope will evolve based on available resources and community interest. This is a multi-year effort.

---

## Collaboration Chronicles
*For more insights, see our [Collaboration Chronicles →](chronicles/)*

### "Here Be Dragons 🐉"

**Early in Phase 2** Claude Code Web (CCW) spent in total 9+ hours diving deep into ATLAS12's architecture. When Paula checked in "Claude, I'm worried. It has been 9 hours non-stop. Are you alright? ... What happened about the false start?" The response was telling, CCW had hit the complexity wall: 
<figure>
  <img src="media/14537.png" alt="Here be dragons" width="650"/>
  <figcaption>
    Kurucz's logic confuses even Claude...
  </figcaption>
</figure>

We learned a lesson, and CCW named it "Here Be Dragons". Legacy code archaeology is more than reading code - it's about understanding the implicit knowledge, the contextual decisions, the "why" behind the "what." Sometimes you need to step back, regroup, and acknowledge when you're lost in the labyrinth. We documented this experience in `docs/archaeology/METHODOLOGY_NOTES.md`, it taught us that we're working on this together. When one of us gets stuck, we pause, discuss, and recalibrate. 

**More stories**: [The basin that wasn't](chronicles/2026-12_the_basin_that_wasnt.md), or six months with a beautiful explanation that was wrong.

---

## Contact

**Paula Coelho** - Universidade de São Paulo  
Project lead and astrophysics expertise

For questions about the project, please open an issue in this repository.

---

<figure>
  <img src="media/PHOTO-2016-ASOS12-SaoPaulo.jpg" alt="Paula with Robert Kurucz at ASOS-12 Colloquium, São Paulo, 2016" width="500"/>
  <figcaption>
    This photo was taken at the ASOS-12 Colloquium in São Paulo, Brazil (2016) - the only time I met Robert Kurucz in person. This project is dedicated to preserving his legacy and continuing his commitment to open scientific computing.
  </figcaption>
</figure>
