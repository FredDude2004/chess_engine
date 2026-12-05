#pragma once
#include <cstdint>

inline std::uint64_t setBit(std::uint64_t& bitboard, int square)
{
	return bitboard |= (1ULL << square);
}

inline std::uint64_t getBit(std::uint64_t& bitboard, int square)
{
	return (bitboard & (1ULL << square));
}

inline std::uint64_t popBit(std::uint64_t& bitboard, int square)
{
	return getBit(bitboard, square) ? bitboard ^= (1ULL << square) : 0;
}

void printBitboard(std::uint64_t bitboard);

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
