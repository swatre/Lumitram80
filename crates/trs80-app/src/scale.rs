//! Mise à l'échelle d'une ligne ou d'une colonne de points.

/// Pour chaque point d'arrivée, les points de départ à mélanger.
pub struct Axis {
    spans: Vec<(usize, Vec<f32>)>,
}

impl Axis {
    /// Moyenne exacte de la surface couverte : net, pour les pixels du TRS-80.
    /// Le point de départ 0 commence en `origin` et occupe `step` points.
    pub fn area(count: usize, origin: f32, step: f32, source: usize) -> Self {
        Self::build(count, source, |out| {
            let start = (out as f32 - origin) / step;
            let end = start + 1.0 / step;
            (
                start,
                end,
                Box::new(move |i| (end.min(i + 1.0) - start.max(i)).max(0.0)),
            )
        })
    }

    /// Filtre triangulaire : doux, pour la photo.
    pub fn smooth(count: usize, start: f32, length: f32, source: usize) -> Self {
        let ratio = length / count as f32;
        let radius = ratio.max(1.0);
        Self::build(count, source, |out| {
            let center = start + (out as f32 + 0.5) * ratio;
            let weight = move |i: f32| (1.0 - (i + 0.5 - center).abs() / radius).max(0.0);
            (center - radius, center + radius, Box::new(weight))
        })
    }

    #[allow(clippy::type_complexity)]
    fn build<'a>(
        count: usize,
        source: usize,
        window: impl Fn(usize) -> (f32, f32, Box<dyn Fn(f32) -> f32 + 'a>),
    ) -> Self {
        let last = source as f32 - 1.0;
        let spans = (0..count).map(|out| {
            let (start, end, weight) = window(out);
            // En dehors de la source, le bord se prolonge.
            let first = start.floor().clamp(0.0, last) as usize;
            let stop = (end.ceil() - 1.0).clamp(first as f32, last) as usize;
            let mut weights: Vec<f32> = (first..=stop).map(|i| weight(i as f32)).collect();
            let total: f32 = weights.iter().sum();
            if total > 0.0 {
                weights.iter_mut().for_each(|w| *w /= total);
            } else {
                weights[0] = 1.0;
            }
            (first, weights)
        });
        Self {
            spans: spans.collect(),
        }
    }

    pub fn len(&self) -> usize {
        self.spans.len()
    }

    /// Mélange des valeurs pour chaque point d'arrivée.
    pub fn samples<'a>(&'a self, source: &'a [f32]) -> impl Iterator<Item = f32> + 'a {
        self.spans.iter().map(|(first, weights)| {
            weights
                .iter()
                .zip(&source[*first..])
                .map(|(w, v)| w * v)
                .sum()
        })
    }

    /// Lignes de départ et poids pour un point d'arrivée.
    pub fn span(&self, out: usize) -> impl Iterator<Item = (usize, f32)> + '_ {
        let (first, weights) = &self.spans[out];
        weights
            .iter()
            .enumerate()
            .map(move |(i, w)| (first + i, *w))
    }
}
