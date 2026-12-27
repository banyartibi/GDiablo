// Minimal test harness for the host:: layer of the SDL-free core (plan item 87).
//
//   HOST_TEST(name) { CHECK(expr); ... }
//
// Every HOST_TEST registers itself; `host_tests [filter]` runs the tests whose name contains the filter,
// prints one line per failed CHECK and exits 1 if any failed.
#pragma once

#include <vector>

namespace host_tests {

struct TestCase {
	const char *name;
	void (*fn)();
};

std::vector<TestCase> &Registry();

struct Registrar {
	Registrar(const char *name, void (*fn)())
	{
		Registry().push_back({ name, fn });
	}
};

void RecordFailure(const char *file, int line, const char *expr);

// Runs fn with its own failure count and returns how many CHECKs failed inside it; prints nothing.
int CountFailures(void (*fn)());

} // namespace host_tests

#define HOST_TEST(name)                                                         \
	static void name();                                                         \
	static const ::host_tests::Registrar name##_registrar(#name, &name); \
	static void name()

#define CHECK(expr)                                                       \
	do {                                                                  \
		if (!(expr)) ::host_tests::RecordFailure(__FILE__, __LINE__, #expr); \
	} while (0)
