// engine/sight.hpp (plan item 118): a Ring of Radiance and a far zoom add up. Until 0.2.5 the zoom took the place of what he wore.
#include "host_test.hpp"

#include "engine/sight.hpp"

using namespace devilution;

HOST_TEST(sight_items_and_zoom_add_up)
{
	CHECK(SightRadius(PlainSight, 0) == 10);
	CHECK(SightRadius(PlainSight, 5) == 15);
	CHECK(SightRadius(14, 0) == 14);     // +40% light radius
	CHECK(SightRadius(12, 2) == 14);
	CHECK(SightRadius(6, 3) == 9);       // -40%: a cursed ring stays a curse
}

HOST_TEST(sight_stays_within_the_light_tables)
{
	CHECK(SightRadius(14, 5) == 15);
	CHECK(SightRadius(2, 0) == 2);
	CHECK(SightRadius(0, 0) == 2);
}
