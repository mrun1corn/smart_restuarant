import React, { useState, useEffect } from 'react';
import { axiosClient } from '../../api/axiosClient.js';
import toast from 'react-hot-toast';
import { Settings, Upload, Trash2, Loader2, Save } from 'lucide-react';

const SettingsPage = () => {
  const [restaurantName, setRestaurantName] = useState('Smart Restaurant');
  const [backgroundImage, setBackgroundImage] = useState('');
  const [loading, setLoading] = useState(true);
  const [saving, setSaving] = useState(false);

  useEffect(() => {
    const fetchSettings = async () => {
      try {
        const res = await axiosClient.get('/settings');
        setRestaurantName(res.data.restaurantName || 'Smart Restaurant');
        setBackgroundImage(res.data.backgroundImage || '');
      } catch {
        toast.error('Failed to load settings');
      } finally {
        setLoading(false);
      }
    };
    fetchSettings();
  }, []);

  const handleFileChange = (e) => {
    const file = e.target.files?.[0];
    if (!file) return;
    const reader = new FileReader();
    reader.onload = () => setBackgroundImage(reader.result);
    reader.readAsDataURL(file);
  };

  const handleSubmit = async (e) => {
    e.preventDefault();
    if (!restaurantName.trim()) {
      toast.error('Restaurant name is required');
      return;
    }
    setSaving(true);
    try {
      await axiosClient.put('/settings', {
        restaurantName: restaurantName.trim(),
        backgroundImage: backgroundImage || null,
      });
      window.dispatchEvent(new Event('settings-updated'));
      toast.success('Settings saved');
    } catch (error) {
      toast.error(error.response?.data?.error || 'Failed to save settings');
    } finally {
      setSaving(false);
    }
  };

  if (loading) {
    return (
      <div className="flex items-center justify-center h-64">
        <Loader2 className="h-8 w-8 animate-spin text-orange-600" />
      </div>
    );
  }

  return (
    <div className="max-w-2xl space-y-6">
      <div>
        <h2 className="text-2xl font-bold text-slate-800 flex items-center gap-2">
          <Settings className="h-6 w-6 text-orange-600" />
          Restaurant Settings
        </h2>
        <p className="text-sm text-slate-500 mt-1">
          Customize your restaurant name and customer menu background image.
        </p>
      </div>

      <form onSubmit={handleSubmit} className="bg-white rounded-2xl border border-slate-200 p-6 space-y-6 shadow-sm">
        <div>
          <label className="block text-sm font-semibold text-slate-700 mb-1.5">
            Restaurant Name
          </label>
          <input
            type="text"
            required
            value={restaurantName}
            onChange={(e) => setRestaurantName(e.target.value)}
            className="w-full px-4 py-2.5 bg-slate-50 border border-slate-200 rounded-xl focus:ring-2 focus:ring-orange-500/20 focus:border-orange-500 outline-none transition-all"
            placeholder="Smart Restaurant"
          />
        </div>

        <div>
          <label className="block text-sm font-semibold text-slate-700 mb-1.5">
            Menu Background Image (Local File or URL)
          </label>
          <div className="flex flex-col sm:flex-row gap-2">
            <input
              type="text"
              value={backgroundImage}
              onChange={(e) => setBackgroundImage(e.target.value)}
              className="flex-1 px-4 py-2.5 bg-slate-50 border border-slate-200 rounded-xl focus:ring-2 focus:ring-orange-500/20 focus:border-orange-500 outline-none transition-all"
              placeholder="Choose a local image or paste URL"
            />
            <label className="px-4 py-2.5 bg-slate-100 hover:bg-slate-200 text-slate-700 text-sm font-semibold rounded-xl cursor-pointer transition-colors flex items-center justify-center gap-2 shrink-0">
              <Upload className="h-4 w-4" />
              Choose File
              <input
                type="file"
                accept="image/*"
                className="hidden"
                onChange={handleFileChange}
              />
            </label>
            {backgroundImage && (
              <button
                type="button"
                onClick={() => setBackgroundImage('')}
                className="px-3 py-2.5 bg-red-50 hover:bg-red-100 text-red-600 rounded-xl transition-colors flex items-center justify-center"
                title="Remove background image"
              >
                <Trash2 className="h-4 w-4" />
              </button>
            )}
          </div>

          {backgroundImage && (
            <div className="mt-4 rounded-xl overflow-hidden border border-slate-200 h-44 bg-slate-100">
              <img
                src={backgroundImage}
                alt="Background preview"
                className="w-full h-full object-cover"
              />
            </div>
          )}
        </div>

        <button
          type="submit"
          disabled={saving}
          className="px-6 py-3 bg-orange-600 text-white font-semibold rounded-xl shadow-lg shadow-orange-600/20 hover:bg-orange-700 transition-all flex items-center gap-2 disabled:opacity-60"
        >
          {saving ? <Loader2 className="h-4 w-4 animate-spin" /> : <Save className="h-4 w-4" />}
          Save Settings
        </button>
      </form>
    </div>
  );
};

export default SettingsPage;
