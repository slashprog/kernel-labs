// SPDX-License-Identifier: GPL-2.0
//! Log a greeting when loaded and a farewell when unloaded.

use kernel::prelude::*;

module! {
    type: HelloLab,
    name: "hello_lab",
    authors: ["KernelLab"],
    description: "A first Rust module for the disposable guest",
    license: "GPL",
}

struct HelloLab;

impl kernel::Module for HelloLab {
    fn init(_module: &'static ThisModule) -> Result<Self> {
        pr_info!("Hello from KernelLab!\n");
        Ok(Self)
    }
}

impl Drop for HelloLab {
    fn drop(&mut self) {
        pr_info!("Goodbye from KernelLab!\n");
    }
}
