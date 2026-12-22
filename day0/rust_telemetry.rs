// SPDX-License-Identifier: GPL-2.0
//! Day 0 reference device. Each write or read transfers one fixed-size sample.
use kernel::{
    fs::{File, Kiocb},
    iov::{IovIterDest, IovIterSource},
    miscdevice::{MiscDevice, MiscDeviceOptions, MiscDeviceRegistration},
    new_mutex,
    prelude::*,
    sync::{Arc, Mutex},
};

module! {
    type: Telemetry,
    name: "rust_telemetry",
    authors: ["KernelLab"],
    description: "Day 0 bounded telemetry queue",
    license: "GPL",
}

const CAPACITY: usize = 64;
const SIZE: usize = 24;

struct Queue {
    samples: [[u8; SIZE]; CAPACITY],
    head: usize,
    count: usize,
}

#[pin_data]
struct Device {
    queue: Arc<Mutex<Queue>>,
}

#[pin_data]
struct Telemetry {
    #[pin]
    _device: MiscDeviceRegistration<Device>,
}

impl kernel::InPlaceModule for Telemetry {
    fn init(_: &'static ThisModule) -> impl PinInit<Self, Error> {
        let options = MiscDeviceOptions { name: c"rust_telemetry" };
        try_pin_init!(Self {
            // SAFETY: the registration stays pinned until module teardown, which drops it.
            _device <- unsafe {
                MiscDeviceRegistration::register(options, try_pin_init!(Device {
                    queue: Arc::pin_init(new_mutex!(Queue {
                        samples: [[0; SIZE]; CAPACITY],
                        head: 0,
                        count: 0,
                    }), GFP_KERNEL)?,
                }))
            },
        })
    }
}

#[vtable]
impl MiscDevice for Device {
    type File = Arc<Mutex<Queue>>;

    fn open(_: &File, dev: &MiscDeviceRegistration<Self>) -> Result<Self::File> {
        Ok(dev.queue.clone())
    }

    fn write_iter(io: Kiocb<'_, Self::File>, src: &mut IovIterSource<'_>) -> Result<usize> {
        if src.len() != SIZE {
            return Err(EINVAL);
        }
        let mut sample = [0; SIZE];
        if src.copy_from_iter(&mut sample) != SIZE {
            return Err(EFAULT);
        }
        let file = io.file();
        let mut q = file.lock();
        if q.count == CAPACITY {
            return Err(EAGAIN);
        }
        let tail = (q.head + q.count) % CAPACITY;
        q.samples[tail] = sample;
        q.count += 1;
        Ok(SIZE)
    }

    fn read_iter(io: Kiocb<'_, Self::File>, dst: &mut IovIterDest<'_>) -> Result<usize> {
        if dst.len() < SIZE {
            return Err(EINVAL);
        }
        let file = io.file();
        let mut q = file.lock();
        if q.count == 0 {
            return Err(EAGAIN);
        }
        if dst.copy_to_iter(&q.samples[q.head]) != SIZE {
            return Err(EFAULT);
        }
        q.head = (q.head + 1) % CAPACITY;
        q.count -= 1;
        Ok(SIZE)
    }
}
