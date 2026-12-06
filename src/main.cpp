// #include "chess_engine/board.hpp"
// #include "chess_engine/utils.hpp"
// #include <cstdint>
//
// using namespace FredFish;
//
// int main()
// {
// 	std::uint64_t bitboard{0ULL};
//
// 	setBit(bitboard, e4);
// 	setBit(bitboard, f2);
// 	setBit(bitboard, c3);
// 	printBitboard(bitboard);
//
// 	popBit(bitboard, e4);
// 	printBitboard(bitboard);
//
// 	popBit(bitboard, e4);
// 	printBitboard(bitboard);
// 	popBit(bitboard, e4);
// 	printBitboard(bitboard);
//
// 	return 0;
// }

#include "chess_engine/chess.hpp"
#include <chrono>
#include <fstream>
#include <iostream>
#include <limits>
#include <string>
#include <string_view>
#include <vector>

struct SearchStats
{
	uint64_t nodesVisited = 0;
	uint64_t leavesEvaluated = 0;
	uint64_t cutoffs = 0;
};

std::ostream& operator<<(std::ostream& os, const SearchStats& s)
{
	os << "SearchStats { nodesVisited: \"" << s.nodesVisited << "\", leavesEvaluated: " << s.leavesEvaluated
	   << ", cutoffs: " << s.cutoffs << " }";
	return os;
}

double getMaterialCount(chess::Board board, chess::Color side)
{
	// ignore the king when counting material
	std::vector<std::pair<chess::PieceType, double>> pieceAndMaterial = {{chess::PieceType::PAWN, 1.0},
																		 {chess::PieceType::KNIGHT, 3.0},
																		 {chess::PieceType::BISHOP, 3.5},
																		 {chess::PieceType::ROOK, 5.0},
																		 {chess::PieceType::QUEEN, 9.0}};

	double materialCount{};
	for (const auto& [pieceType, value] : pieceAndMaterial)
	{
		auto pieceTypeBitBoard{board.pieces(pieceType, side)};
		auto pieceCount{pieceTypeBitBoard.count()};
		materialCount += pieceCount * value;
	}

	return materialCount;
}

double evaluate(chess::Board position)
{
	return getMaterialCount(position, chess::Color::WHITE) - getMaterialCount(position, chess::Color::BLACK);
}

/*
function minimax(node, depth, maximizingPlayer):
	if depth == 0 or isTerminal(node):
		return evaluate(node)

	if maximizingPlayer:
		bestValue := -∞
		for each child of getChildren(node):
			value := minimax(child, depth - 1, false)
			bestValue := max(bestValue, value)
		return bestValue

	else:
		bestValue := +∞
		for each child of getChildren(node):
			value := minimax(child, depth - 1, true)
			bestValue := min(bestValue, value)
		return bestValue
*/

double miniMax(chess::Board& position, int depth, chess::Color side, SearchStats& stats)
{
	stats.nodesVisited++;

	if (depth == 0)
	{
		stats.leavesEvaluated++;
		return evaluate(position);
	}

	chess::Movelist replies;
	chess::movegen::legalmoves(replies, position);

	if (replies.empty())
	{
		stats.leavesEvaluated++;
		return evaluate(position);
	}

	double bestEval = (side == chess::Color::WHITE) ? -std::numeric_limits<double>::infinity()
													: std::numeric_limits<double>::infinity();

	for (const auto& reply : replies)
	{
		position.makeMove(reply);

		double eval = miniMax(position, depth - 1, ~side, stats);

		position.unmakeMove(reply);

		if (side == chess::Color::WHITE)
			bestEval = std::max(bestEval, eval);
		else
			bestEval = std::min(bestEval, eval);
	}

	return bestEval;
}

double miniMaxAlphaBeta(chess::Board& position, int depth, double alpha, double beta, chess::Color side,
						SearchStats& stats)
{
	stats.nodesVisited++;

	if (depth == 0)
	{
		stats.leavesEvaluated++;
		return evaluate(position);
	}

	chess::Movelist replies;
	chess::movegen::legalmoves(replies, position);

	if (replies.empty())
	{
		stats.leavesEvaluated++;
		return evaluate(position);
	}

	if (side == chess::Color::WHITE)
	{
		double bestEval = -std::numeric_limits<double>::infinity();

		for (const auto& reply : replies)
		{
			position.makeMove(reply);

			double eval = miniMaxAlphaBeta(position, depth - 1, alpha, beta, ~side, stats);

			position.unmakeMove(reply);

			bestEval = std::max(bestEval, eval);
			alpha = std::max(alpha, bestEval);

			if (beta <= alpha)
			{
				stats.cutoffs++;
				break;
			}
		}

		return bestEval;
	}
	else
	{
		double bestEval = std::numeric_limits<double>::infinity();

		for (const auto& reply : replies)
		{
			position.makeMove(reply);

			double eval = miniMaxAlphaBeta(position, depth - 1, alpha, beta, ~side, stats);

			position.unmakeMove(reply);

			bestEval = std::min(bestEval, eval);
			beta = std::min(beta, bestEval);

			if (beta <= alpha)
			{
				stats.cutoffs++;
				break;
			}
		}

		return bestEval;
	}
}

int main()
{
	std::vector<std::string_view> positions{
		"rnbqkbnr/pppppppp/8/8/8/8/PPPPPPPP/RNBQKBNR w KQkq - 0 1",				// starting position
		"r1bq1rk1/pppp1ppp/2n2n2/2b1p3/2B1P3/3P1N2/PPP2PPP/RNBQ1RK1 w - - 1 6", // opening position
		"2kr3r/pppqbpp1/2n3n1/3p1b1p/3P4/P1NBBN1P/1PP1QPP1/2KR3R w - h6 0 12",	// middlegame position
		"r3k2r/1bq1ppb1/pn1p1npp/8/1p1PP1PP/2N1BPNR/1PPQ4/2KR1B2 w kq - 0 15",	// complex middlegame position
		"1r6/4kp1R/4p1pP/1p2P1P1/2p2P2/2P3K1/1P6/8 b - - 0 37",					// endgame position
	};

	// write csv file
	std::ofstream report("minimax_vs_alphabeta.csv");

	if (!report.is_open())
	{
		std::cerr << "Error: Could not open file for writing.\n";
		return 1;
	}

	report << "Position,Algorithm,Evaluation,Depth,Time Elapsed in Seconds,Nodes Visited,Leaves Evaluated,Cutoffs\n";

	for (std::size_t position{}; position < positions.size(); ++position)
	{
		for (int depth{2}; depth <= 5; ++depth)
		{
			std::cout << "\n\n---------- Posiiton " << position + 1 << " Depth " << depth << " ----------\n";
			chess::Board board{chess::Board(positions[position])};
			chess::Color side{chess::Color::WHITE};

			SearchStats statsMiniMax{};

			auto start = std::chrono::high_resolution_clock::now();
			double result{miniMax(board, depth, side, statsMiniMax)};
			auto end = std::chrono::high_resolution_clock::now();
			double elapsed = std::chrono::duration<double, std::milli>(end - start).count() / 1000.0;

			// clang-format off
			std::cout << "\nMiniMax Evaluation: " << result
                      << "\nMiniMax Time Elapsed: " << elapsed
					  << "s\nDepth: " << depth;

            report << positions[position] << ","
                   << "MiniMax,"
                   << result << ","
                   << depth << ","
                   << elapsed << ","
                   << statsMiniMax.nodesVisited << ","
                   << statsMiniMax.leavesEvaluated << ","
                   << statsMiniMax.cutoffs << "\n";

			SearchStats statsAlphaBeta{};

			start = std::chrono::high_resolution_clock::now();
			result = miniMaxAlphaBeta(board, depth, -std::numeric_limits<double>::infinity(), std::numeric_limits<double>::infinity(), side, statsAlphaBeta);
			end = std::chrono::high_resolution_clock::now();
			elapsed = std::chrono::duration<double, std::milli>(end - start).count() / 1000.0;

			std::cout << "\n\nAlphaBeta Evaluation: " << result
                      << "\nAlphaBeta Time Elapsed: " << elapsed
					  << "s\nDepth: " << depth;

            report << positions[position] << ","
                   << "AlphaBeta,"
                   << result << ","
                   << depth << ","
                   << elapsed << ","
                   << statsAlphaBeta.nodesVisited << ","
                   << statsAlphaBeta.leavesEvaluated << ","
                   << statsAlphaBeta.cutoffs << "\n";
			// clang-format on
		}
	}

	report.close();
	return 0;
}
