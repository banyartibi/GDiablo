// Self-test of the host test harness (SDL-free core, plan item 87).
#include "host_test.hpp"

namespace {
void AlwaysFailsOnce()
{
	CHECK(1 == 2);
}
} // namespace

HOST_TEST(harness_counts_failures)
{
	CHECK(::host_tests::CountFailures(&AlwaysFailsOnce) == 1);
}
