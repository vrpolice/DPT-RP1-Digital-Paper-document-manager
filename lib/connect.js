async function initialSnapshot(config, operations) {
  try {
    const device = await operations.discover(config);
    const updated = operations.saveConfig({ ...config, ...device });
    return await operations.snapshot(updated);
  } catch (discoveryError) {
    if (config.address) return operations.snapshot(config);
    throw discoveryError;
  }
}

module.exports = { initialSnapshot };
