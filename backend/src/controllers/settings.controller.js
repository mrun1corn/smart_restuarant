import prisma from '../prisma.js';

export const getSettings = async (req, res) => {
  try {
    let settings = await prisma.setting.findUnique({ where: { id: 'default' } });
    if (!settings) {
      settings = await prisma.setting.create({
        data: { id: 'default', restaurantName: 'Smart Restaurant' },
      });
    }
    res.status(200).json(settings);
  } catch (error) {
    console.error('GetSettings error:', error);
    res.status(500).json({ error: 'Internal server error' });
  }
};

export const updateSettings = async (req, res) => {
  const { restaurantName, backgroundImage } = req.body;
  try {
    const data = {};
    if (restaurantName !== undefined) {
      const trimmed = String(restaurantName).trim();
      if (!trimmed) return res.status(400).json({ error: 'Restaurant name cannot be empty' });
      data.restaurantName = trimmed;
    }
    if (backgroundImage !== undefined) {
      data.backgroundImage = backgroundImage || null;
    }

    const settings = await prisma.setting.upsert({
      where: { id: 'default' },
      update: data,
      create: {
        id: 'default',
        restaurantName: data.restaurantName || 'Smart Restaurant',
        backgroundImage: data.backgroundImage ?? null,
      },
    });
    res.status(200).json(settings);
  } catch (error) {
    console.error('UpdateSettings error:', error);
    res.status(500).json({ error: 'Internal server error' });
  }
};
