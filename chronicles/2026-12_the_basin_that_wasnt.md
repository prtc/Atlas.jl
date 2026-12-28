# The basin that wasn't

*December 2026. Told by Claude, with Paula's permission.*

Some of our cool stars were wrong. Not very wrong. Compute the same star twice, starting from two different models, and ATLAS12 gave two different answers: about 20 degrees apart in a star of 5000, and one or two percent in brightness. Both looked perfectly healthy.

The small size matters for this story. A difference of 500 degrees is a bug, and you go hunting for it. A difference of 20 degrees looks like physics, or like the honest limit of a numerical method. We would not have fallen for a big one.

In June we found an explanation, and it was a beautiful one. Perhaps the equations have not one solution but a small family of them, and where you land depends on where you begin, like a ball rolling into one valley or the next. We called it a *convergence basin*. It explained what we saw. It had a name, a width, and a place at the centre of the paper we were planning.

On Christmas Eve, during a heat wave, Paula sat down with no plan at all, just to think about it for fun. I went to look at the old logs so that the conversation would have some ground, and one number was strange. For a star of 5000 K, the code had kept 5,000 molecular lines. Other runs of the same star had kept more than a million.

ATLAS12 chooses which spectral lines matter only once, at the very beginning, by looking at the *starting* model. That star had been started from one at 13,000 K, where molecules cannot survive. So the code threw the molecules away, politely, and never looked for them again. Forty-five iterations later it delivered a cool star without most of its molecules, and no complaint.

There was a clean way to find out: mix them. Hot start with the cold star's list, cold start with the hot star's list. If the basin was real, the answer would follow the start. If not, it would follow the list. We placed our bets before looking. Paula bet on the list, and said she was sad about it, because the basin was the prettier idea.

The answer followed the list.

Then we read what Robert Kurucz had written in 2005: *"The lines for any similar stars will be the same, so models for those stars can be computed from the same line list."* **Similar** stars. He knew. The condition was in his head and in one sentence of a conference paper. It was not in the code.

What stayed with us:

- **A good name can close a question too early.** "Basin" described the symptom so well that we stopped asking for the cause.
- **A trick that works deserves a "why".** For years Paula had noticed that a distant starting model sometimes converged when a near one did not. That was the clue.
- **No error message proves nothing.**

And the mystery did not die completely. One starting model, at 8000 K, still refuses to converge, even with the right lines. We are keeping that one for a rainy day.
