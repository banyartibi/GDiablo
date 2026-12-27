// host/error.hpp (plan item 87, Task 22).
#include "host_test.hpp"

#include <string>
#include <thread>

#include "host/error.hpp"

using namespace devilution;

HOST_TEST(error_is_kept_per_thread_until_cleared)
{
	host::SetError("");
	CHECK(host::GetError().empty());
	host::SetError("Unable to connect");
	CHECK(host::GetError() == "Unable to connect");

	std::string other = "?";
	std::thread([&other] {
		other = host::GetError();
		host::SetError("lwip_close");
	}).join();
	CHECK(other.empty());
	CHECK(host::GetError() == "Unable to connect");

	host::SetError("");
	CHECK(host::GetError().empty());
}
