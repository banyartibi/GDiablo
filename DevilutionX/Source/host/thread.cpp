#include "host/thread.hpp"

#include <memory>
#include <utility>

namespace devilution::host {

namespace {

void *Run(void *argument)
{
	const std::unique_ptr<std::function<void()>> function(static_cast<std::function<void()> *>(argument));
	(*function)();
	return nullptr;
}

} // namespace

bool Thread::Start(std::function<void()> function, size_t stackBytes)
{
	pthread_attr_t attributes;
	if (joinable_ || pthread_attr_init(&attributes) != 0)
		return false;
	auto argument = std::make_unique<std::function<void()>>(std::move(function));
	const bool started = pthread_attr_setstacksize(&attributes, stackBytes) == 0
	    && pthread_create(&handle_, &attributes, Run, argument.get()) == 0;
	pthread_attr_destroy(&attributes);
	if (started) {
		argument.release();
		joinable_ = true;
	}
	return started;
}

bool Thread::Joinable() const
{
	return joinable_;
}

bool Thread::IsCurrent() const
{
	return joinable_ && pthread_equal(handle_, pthread_self()) != 0;
}

void Thread::Join()
{
	if (!joinable_)
		return;
	pthread_join(handle_, nullptr);
	joinable_ = false; // only now: until its end the thread still finds itself with IsCurrent()
}

void Thread::Detach()
{
	if (joinable_.exchange(false))
		pthread_detach(handle_);
}

void ExitThread()
{
	pthread_exit(nullptr);
}

} // namespace devilution::host
