#import "@preview/arkheion:0.1.3": arkheion, arkheion-appendices

#show: arkheion.with(
  title: "An Analysis of Search Algorithms for Chess Engines",
  authors: (
    (name: "Kaleb Duchesneau", email: "kduchesn@pnw.edu", affiliation: "Purdue University Northwest", orcid: "0009-0004-4387-686X"),
  ),
  abstract: [
    A chess engine must do more than know how each piece moves. It must compare possible futures,
    account for an opponent's best response, and do this quickly enough to make a decision. This
    paper introduces the evaluation and search components that make this possible, then examines two
    foundational search algorithms: minimax and minimax with alpha-beta pruning. The work was
    motivated by two goals: completing an honors research project and building the algorithmic
    foundation for a chess engine planned for a senior design project. Both algorithms were
    implemented in C++ and tested on five chess positions at search depths of two through five
    plies. The evaluation function counted material only. Across the 20 paired position-depth tests,
    alpha-beta returned the same evaluation as minimax while visiting 98.61% fewer nodes overall. At
    depth five, it visited 3.50 million nodes rather than 260.98 million, a 98.66% reduction; the
    median measured speedup at that depth was approximately 99 times. The experiment illustrates why
    reducing the amount of search can matter more than simply making each individual operation
    faster. Its limitations, including a side-to-move mismatch in one test position and a
    deliberately simple evaluator, are also discussed.
  ],

  date: "December 5, 2026",
)
#set cite(style: "chicago-author-date")
#set par(justify: true)
#show link: underline

= Introduction

A chess engine is a program that chooses a move by examining a chess position and estimating what is
likely to happen next. That description sounds simple until we consider what happens after a move.
Every legal move creates a new position. The opponent then has a choice of replies, and each reply
creates another set of possibilities. Even a short sequence of moves can lead to thousands or
millions of positions that might be worth examining.

This is the central problem of chess search: the engine has to reason about a large number of
possible futures without spending an unreasonable amount of time looking at them. It cannot simply
examine every possible continuation of the game. Instead, it searches a limited distance into the
future and uses an evaluation function to estimate the quality of the positions it reaches. Claude
Shannon's early work on computer chess described this basic challenge and helped establish the ideas
behind systematic game-tree search (@shannon1950programming).

The distinction between *evaluation* and *search* is important. Evaluation asks, "How good is this
position?" Search asks, "Which move leads to the best position after the opponent has had a chance
to respond?" A useful chess engine needs both. A sophisticated evaluation function cannot help much
if the engine searches too few relevant possibilities, and a deep search is not especially useful if
the engine cannot recognize a promising position when it reaches one.

This paper studies two algorithms that address the search problem: minimax and minimax with
alpha-beta pruning. Minimax provides a straightforward way to choose moves while assuming that both
players make strong decisions. Alpha-beta pruning follows the same decision rule, but avoids
exploring branches that cannot change the answer. The goal is to explain these algorithms from the
ground up and compare their computational cost in a small C++ experiment.

The project grew out of two related interests. The first was to complete an honors research project
while taking an algorithms course. The second was practical preparation for a senior design project:
implementing a chess engine and using it to play a complete game. Understanding search algorithms is
a necessary step toward that goal. The experiment also provides a concrete way to see how an
algorithmic improvement can change the amount of work a program performs.

= Fundamentals of Chess Engines

== Evaluating a Position

Before looking at how an engine searches, it helps to ask how a person evaluates a chess position. A
player rarely considers only the number of pieces on the board. Material matters, but so do
development, king safety, pawn structure, piece activity, control of important squares, and the
stage of the game. A knight trapped on the edge of the board is not as useful as a knight
controlling the center. A king that is safe behind its pawns may be well placed in the opening,
while an active king can become a powerful piece in the endgame.

A computer needs some way to turn these observations into a value it can compare. An *evaluation
function* takes a position as input and returns a numerical score. In many traditional engines, the
score is expressed in centipawns, where 100 centipawns represent the value of approximately one
pawn. A score of +0.50 therefore means that the position is estimated to favor White by about half a
pawn. The number is an estimate of positional advantage, not a promise about the eventual result.

A traditional hand-crafted evaluation function combines several features. Material balance is the
most familiar: a queen is generally more valuable than a rook, and a rook is generally more valuable
than a minor piece. Piece-square tables add or subtract value depending on where a piece is located.
Other terms can reward healthy pawn structures, active pieces, king safety, mobility, and control of
important squares. Some engines also adjust the weights of these features as the game moves from the
opening to the endgame. For example, king safety is usually more urgent when queens remain on the
board, while king activity often becomes more important after major pieces have been traded. These
ideas are common building blocks of classical evaluation functions (@chessprogramming_evaluation).

The experiment in this paper deliberately uses a much simpler evaluator. It counts material and
ignores positional features. Each side's material is calculated using the following values:

#table(
  columns: (1fr, 1fr),
  align: (left, right),
  [*Piece*], [*Value*],
  [Pawn], [1.0],
  [Knight], [3.0],
  [Bishop], [3.5],
  [Rook], [5.0],
  [Queen], [9.0],
  [King], [Not counted],
)

The program then subtracts Black's material from White's material:

$ E(s) = M_("white")(s) - M_("black")(s) $

Here, $s$ is the current board position, and $M$ is the material total for a side. A score of +1.0
means that White has one more pawn's worth of material than Black. A score of -3.0 means that Black
has a three-point material advantage. These values are pawn units, not centipawns. The king is not
assigned a numerical value because it cannot be captured; checkmate must be represented separately
in a complete engine.

This evaluator is intentionally primitive. It cannot recognize that a piece is trapped, that a king
is exposed, or that a pawn is about to promote. It can, however, give both search algorithms the
same consistent score at a leaf node. That makes it useful for a first comparison of search cost,
even though it is not strong enough to play good chess by itself.

Modern engines extend evaluation well beyond a list of hand-written terms. Stockfish uses an
Efficiently Updatable Neural Network, or NNUE, architecture. NNUE is designed around the fact that a
chess move changes only a small part of the board, allowing parts of the network's calculation to be
updated rather than recomputed from scratch (@stockfish_nnue). Leela Chess Zero takes a different
approach: it combines neural-network evaluation with Monte Carlo Tree Search, using a network to
estimate positions and guide which branches deserve attention (@lc0_overview). These systems are
useful examples of how evaluation and search can be combined in different ways.

There is also a special case in which an engine does not need to estimate a position at all. For
sufficiently small endgames, tablebases store precomputed theoretical results. Syzygy tablebases,
for example, provide win-draw-loss information and distance-to-zero information for supported
endgames (@chessbase_syzygy). A tablebase is not a general evaluation function for every chess
position; it is a reference for positions covered by the database.

== Game Trees and Search

Once an engine can assign a score to a position, it needs a way to decide which move is likely to
lead to the best result. This is where a *game tree* comes in. Think of the current board as the
root of a tree. Each legal move creates a child node. Each opponent reply creates another layer of
children, and the process continues as far as the engine chooses to search.

A single move by either player is called a *ply*. Two plies make one complete move pair: White
moves, then Black moves. Search depth is usually measured in plies because it gives an exact count
of how many decisions the engine examines. A search depth of four, for example, looks at two moves
by White and two replies by Black, assuming White is the side to move at the root.

The number of branches leaving a position is its *branching factor*. It changes from position to
position, but chess commonly has dozens of legal moves available. If we use 35 as a rough
illustrative branching factor, the number of possible sequences grows on the order of $35^d$ for
depth $d$. The exact tree is irregular: opening positions, tactical positions, and simplified
endgames have different numbers of legal moves. Still, the important point is that the amount of
work grows exponentially as search gets deeper.

The starting position makes this growth tangible. White has 20 legal first moves. After Black
replies, there are 400 two-ply move sequences. The supplied benchmark's legal-move generator visits
8,902 leaf positions at depth three and 197,281 at depth four from the starting position. By depth
five, the minimax run visits more than five million nodes for this one position. A complete search
of every possible continuation is out of reach, so a practical engine needs a disciplined way to
search only as much as it can afford.

= Minimax Algorithm

== Choosing a Move Against a Strong Opponent

Imagine that you are considering a move in chess. It is not enough to ask whether the move looks
good immediately. You also need to ask what your opponent can do in response. A move that wins a
pawn but allows checkmate is not a good move. In the same way, a chess engine should not assume that
its opponent will cooperate by choosing a weak reply.

Minimax formalizes this idea. It assumes that both players choose moves that are best for
themselves. If the engine is evaluating the position from White's perspective, White tries to
maximize the score and Black tries to minimize it. The algorithm explores each legal move,
recursively evaluates the position that follows, and keeps the best score for the player whose turn
it is.

Because the experiment's evaluator always reports the score from White's perspective, the maximizing
and minimizing roles do not change the meaning of the score. White chooses the largest value; Black
chooses the smallest. In simplified mathematical form:

- When White is to move, choose the maximum value among the legal child positions.
- When Black is to move, choose the minimum value among the legal child positions.
- When the search reaches its depth limit, return the evaluation function's score.

The recursive structure is easier to understand than it may first appear. The function asks for
every legal move, makes one move on the board, calls itself on the resulting position with one less
ply remaining, and then undoes the move before trying the next one. Undoing the move is important:
each sibling branch must start from the same parent position. The implementation uses the `makeMove`
and `unmakeMove` operations provided by the C++ chess library (@disservin_chess_library).

```cpp
double miniMax(chess::Board& position, int depth,
               chess::Color side, SearchStats& stats)
{
    stats.nodesVisited++;

    if (depth == 0) {
        stats.leavesEvaluated++;
        return evaluate(position);
    }

    chess::Movelist moves;
    chess::movegen::legalmoves(moves, position);

    if (moves.empty()) {
        stats.leavesEvaluated++;
        return evaluate(position);
    }

    double best = (side == chess::Color::WHITE)
        ? -std::numeric_limits<double>::infinity()
        :  std::numeric_limits<double>::infinity();

    for (const auto& move : moves) {
        position.makeMove(move);
        double value = miniMax(position, depth - 1, ~side, stats);
        position.unmakeMove(move);

        // here in a real implementation the move would be returned
        if (side == chess::Color::WHITE)
            best = std::max(best, value);
        else
            best = std::min(best, value);
    }

    return best;
}
```

The code follows the definition directly. It does not need to know which move is best in advance. It
checks the candidate moves, asks the same question one level deeper, and compares the results. This
simplicity is the strength of minimax: it gives a clear baseline for what it means to choose a move
under the assumption that both sides play optimally within the searched horizon.

== The Cost of Searching Every Branch

The problem is that minimax does not skip any legal branch. If a position has 30 legal moves and
each reply also has 30 legal moves, just two plies can create 900 leaf positions. Four plies can
create hundreds of thousands. The exact count depends on the position, but the general time
complexity is $O(b^d)$, where $b$ is the effective branching factor and $d$ is the search depth.

The implementation performs a depth-first traversal. It does not keep the entire game tree in memory
at once; it keeps the current board state, the move lists needed at each recursion level, and the
recursive call stack. Even so, the time cost becomes the limiting factor very quickly. The
starting-position result at depth five illustrates the problem: minimax visits 5,072,213 nodes for
that one position, compared with 206,604 nodes at depth four.

The same growth appears in the experiment's other positions. The complex middlegame position
required more than 100 million node visits at depth five. This is not because the algorithm is doing
something unusual. It is simply following every legal continuation that fits within the requested
depth. If an engine wants to search deeper, it needs a way to recognize when part of the tree does
not need to be explored.

= Alpha-Beta Pruning

== Proving That a Branch Cannot Matter

Alpha-beta pruning improves minimax without changing the decision rule. The key observation is that
an engine does not always need the exact score of every branch. Sometimes it already knows enough to
prove that a branch cannot become the best choice.

Consider a position where White is choosing between two moves. The first move has already been shown
to guarantee a score of at least +2.0. While examining the second move, suppose Black can force the
score down to +1.0. White would never choose that second move over the first, because it is already
known to be worse. The remaining replies under the second move cannot make it attractive enough to
change White's decision. The engine can stop examining that branch.

Alpha-beta keeps two bounds while searching. *Alpha* is the best score that the maximizing player
can already guarantee. *Beta* is the best score that the minimizing player can already guarantee. As
the search proceeds, alpha can only increase and beta can only decrease. When the bounds meet or
cross, written as `beta <= alpha`, the remaining moves in that branch cannot affect the final
minimax choice. The search can return immediately. This is the cutoff.

The following excerpt shows the central idea in the implementation. The White branch raises alpha
when it finds a better score; the Black branch lowers beta when it finds a smaller score. Both
branches stop when the bounds cross.

```cpp
// After searching a child position and restoring the board:
if (side == chess::Color::WHITE) {
    bestEval = std::max(bestEval, eval);
    alpha = std::max(alpha, bestEval);
} else {
    bestEval = std::min(bestEval, eval);
    beta = std::min(beta, bestEval);
}

if (beta <= alpha) {
    stats.cutoffs++;
    break;
}
```

The pruning rule is exact. Alpha-beta does not guess that a branch is unimportant; it uses bounds
established by other parts of the tree to prove that the branch cannot change the result. As a
result, a correctly implemented alpha-beta search returns the same minimax score at a fixed depth.

Its worst-case time complexity is still \(O(b^d)\), where \(b\) is the branching factor and \(d\) is
the search depth. However, with ideal move ordering, alpha-beta can reduce the number of positions
it needs to examine to approximately \(O(b^{d/2})\). This is a substantial difference. While minimax
examines a tree that grows exponentially with depth, alpha-beta can reduce the effective exponent by
roughly half. This means that, under favorable conditions, alpha-beta can search approximately twice
as deeply using a similar amount of computational work.

We can express this improvement as a reduction factor. Minimax examines approximately \(b^d\)
positions, while ideally ordered alpha-beta examines approximately \(b^{d/2}\). Dividing the two
gives an idealized reduction factor of:

$ R_"theoretical" approx frac(b^d, b^(d/2)) = b^(d/2) $


For this comparison, we will use an average branching factor of 35, as introduced earlier in the discussion of chess game trees. This gives us a theoretical reference for how much work alpha-beta could eliminate under favorable conditions. For example, at a search depth of four, the theoretical reduction factor is approximately \(35^2 = 1,225\). In other words, an ideally ordered alpha-beta search could examine roughly one position for every 1,225 positions examined by minimax.

These values represent an idealized best-case comparison rather than a prediction of what every implementation will achieve. The theoretical improvement assumes particularly favorable move ordering, and the actual branching factor varies between positions. Knuth and Moore's analysis describes this behavior and demonstrates the importance of move ordering (@knuth1975alphabeta).

== What the Experiment Shows

The benchmark results demonstrate the practical effect of pruning. Across the five positions,
alpha-beta visited fewer nodes at every tested depth. The difference became larger as the search
went deeper. At depth two, it reduced node visits by 69.5%. At depth five, it reduced them by 98.7%.

#figure(
  image("figures/nodes_by_depth.png", width: 100%),
  caption: [Total nodes visited by both algorithms across the five test positions. The vertical axis is logarithmic because the node counts span several orders of magnitude.]
) <fig:nodes>

The logarithmic scale in @fig:nodes is useful because the difference is large enough that a normal
linear axis would make the alpha-beta curve difficult to see. Both algorithms do more work as depth
increases, but alpha-beta grows much more slowly in this experiment. It still searches millions of
nodes at depth five, but it avoids most of the work performed by minimax.

#figure(
  image("figures/node_reduction_by_depth.png", width: 100%),
  caption: [Percentage reduction in node visits from minimax to alpha-beta, pooled across the five positions at each depth.]
) <fig:reduction>

The reduction is not a fixed property of the algorithm. It depends on the search tree and move
order. The increasing reduction in @fig:reduction is a result from this set of positions, not a
guarantee that every chess position will behave the same way. Still, it illustrates why alpha-beta
is a standard part of practical game-tree search: a large number of branches can often be ruled out
before the search reaches its nominal depth.

= Additional Search Optimizations

Alpha-beta is one important improvement, but it is not the only way to make a chess engine search
more effectively. Practical engines combine several techniques. Some help the engine find useful
bounds sooner; others avoid repeating work that has already been done.

== Iterative Deepening

A fixed-depth search asks for one answer: search to depth six, for example, and return the best move
found. The difficulty is that the engine may not know in advance how long that search will take. If
it runs out of time partway through, it may not have a completed result to return.

Iterative deepening solves this by searching the same position repeatedly, increasing the depth each
time. The engine first searches to depth one, then depth two, then depth three, and so on until it
reaches its time limit. It always has a completed result from the last finished iteration. That is
useful in a timed game because the engine can return a move even if it cannot finish the next depth.

At first glance, repeating the earlier search seems wasteful. In practice, the earlier iterations
provide information that can make later ones faster. The best move found at a shallow depth can be
searched first at the next depth. This improves move ordering, which gives alpha-beta better bounds
and creates more opportunities to prune. Iterative deepening is therefore not simply a fallback
strategy; it can improve the efficiency of the deeper search as well
(@chessprogramming_iterative_deepening).

== Transposition Tables

A second source of wasted work occurs when different move sequences lead to the same board position.
This is called a *transposition*. For example, moving a knight and then a bishop can sometimes reach
the same position as moving the bishop and then the knight. The paths through the tree are
different, but the resulting position may be identical in every way that matters to the search.

Without remembering earlier work, minimax may search that position more than once. A *transposition
table* stores information about positions the engine has already examined. When the same position
appears again, the engine can reuse the stored result instead of repeating the full search. A useful
entry usually records a position key, the depth searched, a score or bound, and often the best move
found. The depth and bound are important: a score calculated from a shallow search is not
automatically a valid replacement for the result of a deeper search. Transposition tables are a
common companion to alpha-beta search (@chessprogramming_transposition).

A transposition table also helps move ordering. If the table remembers a strong move for a position,
the engine can try that move first when it encounters the position again. That can improve pruning
even when the stored score is not deep enough to answer the current search directly.

== The Larger Lesson

These techniques point to a broader engineering principle. An engine can become faster by making
each node cheaper to evaluate, but it can also become faster by visiting fewer nodes in the first
place. Alpha-beta pruning, iterative deepening, move ordering, and transposition tables all reduce
wasted search or make the search more selective. Better board representations and move-generation
data structures can reduce the cost of the remaining work. Low-level optimizations are useful, but
they are most valuable after the algorithm is doing a reasonable amount of work.

The present experiment directly measures only alpha-beta pruning. It does not compare bitboards with
array-based boards, alternative move generators, or low-level compiler optimizations. Therefore, it
cannot establish that algorithmic changes always matter more than micro-optimizations. What it does
show is that an algorithmic change can remove nearly all of the nodes that a straightforward search
would otherwise examine.

= Experiment

== Research Question and Test Positions

The experiment asks a focused question: when minimax and alpha-beta search the same chess positions
to the same depth, how much work can alpha-beta avoid while preserving the minimax evaluation? Five
positions were selected from the 2026 FIDE World Championship match between Gukesh D and Javokhir
Sindarov, which was being played during the preparation of this paper (@fide_wcc_2026). The
positions represent different stages and structures of a game:

#table(
  columns: (auto, 1.6fr, 1fr),
  align: (left, left, center),
  [*Position*], [*Description in the source code*], [*Side to move in FEN*],
  [1], [Starting position], [White],
  [2], [Opening position], [White],
  [3], [Middlegame position], [White],
  [4], [Complex middlegame position], [White],
  [5], [Endgame position], [Black],
)

Each position was searched at depths two, three, four, and five plies. Both algorithms used the same
board representation, legal-move generator, evaluator, depth limit, and initial side argument. This
produced 20 paired comparisons, or 40 individual searches. The program used the `chess-library` C++
library for board state and legal move generation (@disservin_chess_library).

== Implementation and Measurements

The evaluation function counted material only, using the values listed earlier. Black's material
total was subtracted from White's total, so positive values favored White and negative values
favored Black. The king was ignored in the material count. At each search node, the program recorded
the total number of nodes visited. It also counted leaf evaluations and, for alpha-beta, cutoff
events.

Elapsed time was measured around each search using C++'s `high_resolution_clock`. The results file
contains one timing for each algorithm, position, and depth. There were no repeated timing trials,
so the time measurements should be treated as observations from this run rather than stable
averages. Node counts are a more direct measure of the amount of search performed and are not
affected by temporary operating-system scheduling or background load in the same way that wall-clock
time can be.

The supplied CSV had a formatting issue in its alpha-beta rows: the algorithm name and evaluation
score were joined into one field. The numeric suffix was separated during analysis, and all 20
alpha-beta scores matched the corresponding minimax scores in the console output. The normalized
data file is included with the paper materials.

One implementation detail affects how the fifth test should be interpreted. The FEN for the endgame
position specifies that Black is to move, but `main.cpp` initializes the search side as White for
every position. Thus, both algorithms search that position as though White were to move. This does
not invalidate the comparison of the two algorithms on the same generated tree, but it does mean
that the fifth test is not a faithful search from the side to move encoded in its FEN. The endgame
result should be rerun after the program reads the side-to-move field from the FEN.

== Results

Table @tbl:results summarizes the node counts and pruning activity pooled across all five positions
at each depth. The reduction is calculated as one minus the alpha-beta node count divided by the
minimax node count. The reported speedup is the median of the five paired wall-clock ratios at that
depth. A median is used because a single unusually slow timing can pull an arithmetic mean upward,
especially when the total search time becomes large.


#figure(
  table(
    columns: (auto, 1.2fr, 1.2fr, auto, auto, auto),
    align: center,
    inset: 5pt,
    [*Depth*],
    [*Minimax nodes*],
    [*Alpha-beta nodes*],
    [*Reduction*],
    [*Experimental factor*],
    [*Theoretical factor*],

    [2], [5,110], [1,557], [69.5%], [3.28x], [35x],
    [3], [181,596], [24,087], [86.7%], [7.54x], [207x],
    [4], [6,913,490], [210,188], [97.0%], [32.89x], [1,225x],
    [5], [260,980,552], [3,498,400], [98.7%], [74.60x], [7,247x],
  ),
  caption: [
    Experimental node reductions compared with idealized theoretical
    reductions, using a branching factor of 35. Experimental node counts
    are pooled across all five test positions.
  ]
) <tbl:results>

Across all 20 paired tests, minimax visited 268,080,748 nodes. Alpha-beta visited 3,734,232, a
reduction of 98.61%. The median paired speedup across all tests was 15.8 times. The gap becomes more
pronounced as depth increases: at depth five, alpha-beta visits about one node for every 74.6 nodes
visited by minimax. This is the main result of the experiment.

The results also show that alpha-beta preserves the answer in the tested cases. For every position
and depth, the evaluation returned by alpha-beta matched the evaluation returned by minimax. That is
what we expect from correct alpha-beta pruning: the algorithm changes how much of the tree it needs
to inspect, not the minimax value of the root position.

#figure(
  image("figures/runtime_by_depth.png", width: 100%),
  caption: [
    Accumulated measured runtime for the five positions at each depth. Each point sums the five
    individual timings recorded in the supplied CSV; the vertical axis is logarithmic.
  ]
) <fig:runtime>

The difference between the theoretical and experimental reduction factors is worth examining. At
depth two, the theoretical factor is 35, while the experiment achieves a factor of approximately
3.28. At depth five, the theoretical factor grows to roughly 7,247, while the measured factor
reaches 74.60. Although the experimental results fall well short of the theoretical best case, the
improvement becomes substantially larger as the search depth increases.

There are several reasons for this difference. Most importantly, the theoretical best case assumes
ideal move ordering. Alpha-beta is most effective when it examines the strongest candidate moves
first, allowing it to establish restrictive alpha and beta bounds early in the search. Once these
bounds become sufficiently restrictive, entire branches can be eliminated without being explored.

The implementation used in this experiment does not include a dedicated move-ordering heuristic.
Instead, it examines moves in the order returned by the chess library. There is no guarantee that
this order places the most promising moves first. Consequently, the algorithm may examine several
unnecessary branches before finding the bounds needed to prune them. This limits the amount of
pruning that can occur.

Another important difference is that the theoretical analysis assumes a relatively uniform branching
factor. Real chess positions do not have a constant number of legal moves. Opening positions,
complex middlegames, and simplified endgames can have very different numbers of legal continuations.
The value of 35 is therefore a useful approximation rather than an exact description of the search
trees used in the experiment.

Despite these differences, the experiment demonstrates the practical benefit of alpha-beta pruning.
The reduction factor increases from 3.28 at depth two to 74.60 at depth five. This suggests that the
benefit of pruning becomes increasingly significant as the search grows deeper. While this
implementation does not approach the theoretical best case, it still eliminates a substantial amount
of unnecessary work without changing the resulting minimax evaluation.

== Limitations and Improvements to the Experiment

The first limitation is the evaluator. Material counting is easy to explain and makes the search
comparison straightforward, but it ignores positional features that matter in real chess. A better
evaluator could add piece-square tables, pawn structure, king safety, mobility, and game-phase
adjustments. A neural network evaluator would be another direction, although it would introduce
additional implementation and performance questions.

The second limitation is terminal-position handling. The current code stops when there are no legal
moves, but it returns the material evaluation in that case. It does not distinguish checkmate from
stalemate or assign a mate score. A complete chess engine must identify these outcomes explicitly.
It should also account for repetition and draw rules when those rules are part of the search.

Finally, the benchmark uses only five positions, depths two through five, and one timing measurement
per search. It does not include repeated trials, a range of random or tactical positions, move
ordering, iterative deepening, or a transposition table. A stronger follow-up experiment would
correct the side-to-move issue, add proper terminal scoring, run each case several times, report the
hardware and compiler configuration, and test deeper searches. It could then add move ordering and
transposition tables one at a time to measure their separate contributions.

= Conclusion

Minimax gives a clear answer to the question of how a chess engine should choose among moves when
both players are assumed to make the best decisions available within the search depth. Its weakness
is that it examines every legal continuation. As the depth increases, this becomes expensive very
quickly.

Alpha-beta pruning keeps the same decision rule but uses bounds to stop searching branches that
cannot change the result. In the experiment, both algorithms returned identical evaluations for all
20 paired tests, but alpha-beta visited 98.61% fewer nodes overall. At depth five, the reduction was
98.66%, and the median measured speedup was about 99 times. Those numbers come from a small
benchmark with one timing per case, so they should be read as evidence of the technique's potential
rather than as a universal performance promise.

The practical lesson is that a chess engine's performance depends not only on how quickly it
evaluates one position, but also on how many positions it decides it needs to evaluate. Alpha-beta
pruning addresses the second problem. Iterative deepening and transposition tables build on the same
idea by improving move order and avoiding repeated work. Together, these techniques provide a
foundation for a more capable engine.

For the planned senior design project, the next step is not simply to make the current code run
faster. It is to make the search more complete and more selective: correct side-to-move handling,
recognize checkmate and draws, improve the evaluation function, order moves intelligently, and add a
transposition table. Once those pieces are in place, lower-level optimizations can be measured
against a much more meaningful baseline.

#pagebreak()
#bibliography("bibliography.bib")
