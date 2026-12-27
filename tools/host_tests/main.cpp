// Runner for the host tests (see host_test.hpp).
#include "host_test.hpp"

#include <cstdio>
#include <cstring>

namespace host_tests {
namespace {
const char *g_currentTest = "";
int g_failures = 0;   // failed CHECKs of the current test
int *g_capture = nullptr; // set while CountFailures runs a function
} // namespace

std::vector<TestCase> &Registry()
{
	static std::vector<TestCase> tests;
	return tests;
}

void RecordFailure(const char *file, int line, const char *expr)
{
	if (g_capture != nullptr) {
		++*g_capture;
		return;
	}
	++g_failures;
	std::printf("FAIL %s %s:%d %s\n", g_currentTest, file, line, expr);
}

int CountFailures(void (*fn)())
{
	int count = 0;
	int *outer = g_capture;
	g_capture = &count;
	fn();
	g_capture = outer;
	return count;
}

} // namespace host_tests

int main(int argc, char **argv)
{
	const char *filter = argc > 1 ? argv[1] : "";
	int run = 0;
	int failedTests = 0;
	for (const auto &test : host_tests::Registry()) {
		if (std::strstr(test.name, filter) == nullptr)
			continue;
		host_tests::g_currentTest = test.name;
		host_tests::g_failures = 0;
		test.fn();
		++run;
		if (host_tests::g_failures > 0)
			++failedTests;
	}
	std::printf("%d tests, %d failed\n", run, failedTests);
	return (failedTests > 0 || run == 0) ? 1 : 0;
}
