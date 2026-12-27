// host/environment.hpp (plan item 22): Godot hands the engine its folders with OS.set_environment(), which asks the system.
#include "host_test.hpp"

#include <cstdlib>
#include <string>

#ifdef _WIN32
#include "host/windows_text.hpp"
#endif

#include "host/environment.hpp"

using namespace devilution;

namespace {

/** As Godot does it. */
void SystemSets(const char *name, const char *value)
{
#ifdef _WIN32
	::SetEnvironmentVariableW(host::Wide(name).c_str(), value != nullptr ? host::Wide(value).c_str() : nullptr);
#else
	if (value != nullptr)
		setenv(name, value, 1);
	else
		unsetenv(name);
#endif
}

} // namespace

HOST_TEST(environment_sees_what_was_set_after_the_start)
{
	CHECK(!host::Environment("D1DE_HOST_TEST"));
	SystemSets("D1DE_HOST_TEST", "C:/Users/\xC3\x81rp\xC3\xA1" "d/saves");
	CHECK(host::Environment("D1DE_HOST_TEST").value_or("") == "C:/Users/\xC3\x81rp\xC3\xA1" "d/saves");
	SystemSets("D1DE_HOST_TEST", std::string(5000, 'x').c_str());
	CHECK(host::Environment("D1DE_HOST_TEST").value_or("").size() == 5000);
	SystemSets("D1DE_HOST_TEST", nullptr);
	CHECK(!host::Environment("D1DE_HOST_TEST"));
}

HOST_TEST(environment_empty_counts_as_not_set)
{
	SystemSets("D1DE_HOST_TEST", "");
	CHECK(!host::Environment("D1DE_HOST_TEST"));
	SystemSets("D1DE_HOST_TEST", nullptr);
}
