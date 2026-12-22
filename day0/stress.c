// SPDX-License-Identifier: GPL-2.0
// Static guest collector and injector. Exercise one shared FIFO across two opens.
#include <errno.h>
#include <fcntl.h>
#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>
#include <sys/wait.h>
#include <time.h>
#include <unistd.h>

#define DEVICE "/dev/rust_telemetry"
#define SECOND 1000000000ULL
#define CHECK(expr) do { if (!(expr)) { perror(#expr); exit(1); } } while (0)

struct sample { uint64_t sequence, timestamp, value; };
_Static_assert(sizeof(struct sample) == 24, "record size");

static uint64_t now(void)
{
    struct timespec t;
    CHECK(clock_gettime(CLOCK_MONOTONIC, &t) == 0);
    return t.tv_sec * SECOND + t.tv_nsec;
}

static void send_sample(int fd, uint64_t sequence)
{
    struct sample event = { sequence, now(), sequence ^ 0x74 };
    for (;;) {
        ssize_t n = write(fd, &event, sizeof(event));
        if (n == sizeof(event))
            return;
        CHECK(n == -1 && errno == EAGAIN);
        usleep(100);
    }
}

int main(void)
{
    int fd = open(DEVICE, O_RDWR);
    struct sample event = {0};
    CHECK(fd >= 0);
    CHECK(read(fd, &event, sizeof(event)) == -1 && errno == EAGAIN);
    CHECK(write(fd, &event, 1) == -1 && errno == EINVAL);
    for (unsigned i = 1; i <= 64; i++)
        send_sample(fd, i);
    CHECK(write(fd, &event, sizeof(event)) == -1 && errno == EAGAIN);
    uint64_t start = now();
    pid_t child = fork();
    CHECK(child >= 0);
    if (!child) {
        close(fd);
        fd = open(DEVICE, O_WRONLY);
        CHECK(fd >= 0);
        for (uint64_t i = 65; now() - start < 60 * SECOND; i++)
            send_sample(fd, i);
        send_sample(fd, 0);
        return 0;
    }
    uint64_t count = 0, last = 0;
    for (;;) {
        ssize_t n = read(fd, &event, sizeof(event));
        if (n < 0 && errno == EAGAIN) {
            usleep(100);
            continue;
        }
        CHECK(n == sizeof(event));
        if (!event.sequence)
            break;
        CHECK(event.sequence == ++count && event.value == (count ^ 0x74));
        CHECK(event.timestamp >= last);
        last = event.timestamp;
    }
    int status;
    CHECK(waitpid(child, &status, 0) == child && status == 0);
    CHECK(count > 64);
    printf("DAY0 STRESS %llu %llu\n", (unsigned long long)(now() - start),
           (unsigned long long)count);
    return 0;
}
