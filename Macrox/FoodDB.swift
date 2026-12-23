import Foundation

/// Generic foods without a barcode. Values per 100 g (or 100 ml), mostly from USDA FoodData Central;
/// Mexican items are typical averages. The user can adjust any value when adding.
struct BasicFood: Identifiable {
    let name: String
    let category: String
    let per100: Macros
    let portionLabel: String
    let portionGrams: Double
    var id: String { name }

    var template: FoodTemplate {
        FoodTemplate(name: name, baseGrams: 100, base: per100, qty: portionGrams,
                     servingGrams: portionGrams, servingLabel: portionLabel)
    }
}

enum FoodDB {
    private static func f(_ name: String, _ cat: String, _ kcal: Double, _ p: Double, _ c: Double, _ fat: Double,
                          _ label: String, _ g: Double) -> BasicFood {
        BasicFood(name: name, category: cat, per100: Macros(kcal: kcal, p: p, c: c, f: fat), portionLabel: label, portionGrams: g)
    }

    static let categories = ["Cereales y granos", "Frutas", "Verduras", "Proteínas", "Leguminosas",
                             "Lácteos", "Grasas y semillas", "Bebidas", "Otros"]

    static let all: [BasicFood] = [
        // Cereales y granos
        f("Avena en hojuelas (cruda)", "Cereales y granos", 379, 13.2, 67.7, 6.5, "½ taza", 40),
        f("Arroz blanco cocido", "Cereales y granos", 130, 2.7, 28.2, 0.3, "1 taza", 160),
        f("Arroz integral cocido", "Cereales y granos", 123, 2.7, 25.6, 1.0, "1 taza", 160),
        f("Arroz blanco crudo", "Cereales y granos", 365, 7.1, 80, 0.7, "¼ taza", 45),
        f("Tortilla de maíz", "Cereales y granos", 218, 5.7, 44.6, 2.9, "1 pieza", 30),
        f("Tortilla de harina", "Cereales y granos", 304, 8.2, 49.6, 8.0, "1 pieza", 45),
        f("Pan blanco de caja", "Cereales y granos", 266, 8.9, 49, 3.3, "1 rebanada", 27),
        f("Pan integral", "Cereales y granos", 252, 12.4, 42.7, 3.5, "1 rebanada", 28),
        f("Bolillo", "Cereales y granos", 276, 9, 55, 2, "1 pieza", 70),
        f("Pasta cocida", "Cereales y granos", 158, 5.8, 30.9, 0.9, "1 taza", 140),
        f("Pasta cruda", "Cereales y granos", 371, 13, 75, 1.5, "1 porción", 80),
        f("Papa cocida", "Cereales y granos", 87, 1.9, 20.1, 0.1, "1 mediana", 150),
        f("Camote cocido", "Cereales y granos", 90, 2, 20.7, 0.2, "1 mediano", 150),
        f("Quinoa cocida", "Cereales y granos", 120, 4.4, 21.3, 1.9, "1 taza", 185),
        f("Elote cocido (granos)", "Cereales y granos", 96, 3.4, 21, 1.5, "1 taza", 150),
        f("Granola", "Cereales y granos", 450, 10, 65, 17, "¼ taza", 30),
        f("Cereal de hojuelas de maíz", "Cereales y granos", 357, 7.5, 84, 0.4, "1 taza", 30),
        f("Palomitas naturales", "Cereales y granos", 387, 13, 78, 4.5, "3 tazas", 24),
        f("Tostada de maíz", "Cereales y granos", 474, 6.2, 62.9, 22.9, "1 pieza", 13),
        f("Totopos", "Cereales y granos", 489, 6.6, 63.8, 23.4, "1 puño", 28),
        f("Galletas María", "Cereales y granos", 430, 7, 75, 11, "4 piezas", 25),
        f("Pan dulce (concha)", "Cereales y granos", 380, 7, 55, 14, "1 pieza", 80),

        // Frutas
        f("Plátano", "Frutas", 89, 1.1, 22.8, 0.3, "1 mediano", 118),
        f("Manzana", "Frutas", 52, 0.3, 13.8, 0.2, "1 mediana", 180),
        f("Naranja", "Frutas", 47, 0.9, 11.8, 0.1, "1 mediana", 130),
        f("Fresas", "Frutas", 32, 0.7, 7.7, 0.3, "1 taza", 150),
        f("Mango", "Frutas", 60, 0.8, 15, 0.4, "1 pieza", 200),
        f("Papaya", "Frutas", 43, 0.5, 10.8, 0.3, "1 taza", 145),
        f("Sandía", "Frutas", 30, 0.6, 7.6, 0.2, "1 taza", 150),
        f("Melón", "Frutas", 34, 0.8, 8.2, 0.2, "1 taza", 160),
        f("Piña", "Frutas", 50, 0.5, 13.1, 0.1, "1 taza", 165),
        f("Uvas", "Frutas", 69, 0.7, 18.1, 0.2, "1 taza", 150),
        f("Pera", "Frutas", 57, 0.4, 15.2, 0.1, "1 mediana", 178),
        f("Kiwi", "Frutas", 61, 1.1, 14.7, 0.5, "1 pieza", 75),
        f("Arándanos", "Frutas", 57, 0.7, 14.5, 0.3, "1 taza", 148),
        f("Frambuesas", "Frutas", 52, 1.2, 11.9, 0.7, "1 taza", 123),
        f("Durazno", "Frutas", 39, 0.9, 9.5, 0.3, "1 pieza", 150),
        f("Guayaba", "Frutas", 68, 2.6, 14.3, 1.0, "1 pieza", 55),
        f("Mandarina", "Frutas", 53, 0.8, 13.3, 0.3, "1 pieza", 88),
        f("Toronja", "Frutas", 42, 0.8, 10.7, 0.1, "½ pieza", 123),
        f("Aguacate", "Frutas", 160, 2, 8.5, 14.7, "⅓ pieza", 50),
        f("Pasas", "Frutas", 299, 3.1, 79.2, 0.5, "2 cdas", 20),
        f("Dátil", "Frutas", 277, 1.8, 75, 0.2, "1 pieza", 24),

        // Verduras
        f("Brócoli cocido", "Verduras", 35, 2.4, 7.2, 0.4, "1 taza", 156),
        f("Espinaca", "Verduras", 23, 2.9, 3.6, 0.4, "1 taza", 30),
        f("Lechuga", "Verduras", 15, 1.4, 2.9, 0.2, "1 taza", 50),
        f("Jitomate", "Verduras", 18, 0.9, 3.9, 0.2, "1 pieza", 120),
        f("Pepino", "Verduras", 15, 0.7, 3.6, 0.1, "1 taza", 120),
        f("Zanahoria", "Verduras", 41, 0.9, 9.6, 0.2, "1 pieza", 60),
        f("Calabacita", "Verduras", 17, 1.2, 3.1, 0.3, "1 taza", 120),
        f("Cebolla", "Verduras", 40, 1.1, 9.3, 0.1, "¼ taza", 40),
        f("Champiñones", "Verduras", 22, 3.1, 3.3, 0.3, "1 taza", 70),
        f("Nopales cocidos", "Verduras", 15, 1.4, 3.3, 0.1, "1 taza", 150),
        f("Chayote cocido", "Verduras", 22, 0.6, 4.5, 0.5, "1 taza", 160),
        f("Ejotes cocidos", "Verduras", 35, 1.9, 7.9, 0.3, "1 taza", 125),
        f("Pimiento morrón", "Verduras", 31, 1, 6, 0.3, "1 pieza", 120),
        f("Coliflor", "Verduras", 25, 1.9, 5, 0.3, "1 taza", 100),
        f("Chícharos", "Verduras", 81, 5.4, 14.5, 0.4, "½ taza", 80),

        // Proteínas
        f("Pechuga de pollo cocida", "Proteínas", 165, 31, 0, 3.6, "1 pieza", 120),
        f("Pechuga de pollo cruda", "Proteínas", 120, 22.5, 0, 2.6, "1 pieza", 150),
        f("Muslo de pollo cocido (sin piel)", "Proteínas", 179, 24.8, 0, 8.2, "1 pieza", 70),
        f("Carne molida de res 90/10 cocida", "Proteínas", 217, 26.1, 0, 11.8, "1 porción", 100),
        f("Bistec de res cocido", "Proteínas", 200, 29, 0, 9, "1 pieza", 120),
        f("Lomo de cerdo cocido", "Proteínas", 143, 26, 0, 3.5, "1 porción", 100),
        f("Salmón cocido", "Proteínas", 206, 22, 0, 12.4, "1 filete", 150),
        f("Atún en agua (escurrido)", "Proteínas", 116, 25.5, 0, 0.8, "1 lata", 120),
        f("Tilapia cocida", "Proteínas", 128, 26.2, 0, 2.7, "1 filete", 120),
        f("Camarón cocido", "Proteínas", 99, 24, 0.2, 0.3, "1 porción", 100),
        f("Huevo", "Proteínas", 143, 12.6, 0.7, 9.5, "1 pieza", 50),
        f("Clara de huevo", "Proteínas", 52, 10.9, 0.7, 0.2, "1 pieza", 33),
        f("Jamón de pavo", "Proteínas", 110, 17, 2, 3.5, "1 rebanada", 20),
        f("Tofu firme", "Proteínas", 144, 17.3, 2.8, 8.7, "1 porción", 100),
        f("Proteína en polvo (whey)", "Proteínas", 400, 80, 8, 6, "1 scoop", 30),

        // Leguminosas
        f("Frijoles cocidos", "Leguminosas", 132, 8.9, 23.7, 0.5, "½ taza", 86),
        f("Frijoles refritos", "Leguminosas", 150, 6, 18, 6, "½ taza", 120),
        f("Lentejas cocidas", "Leguminosas", 116, 9, 20.1, 0.4, "½ taza", 100),
        f("Garbanzos cocidos", "Leguminosas", 164, 8.9, 27.4, 2.6, "½ taza", 82),
        f("Edamame", "Leguminosas", 121, 11.9, 8.9, 5.2, "½ taza", 75),
        f("Hummus", "Leguminosas", 166, 7.9, 14.3, 9.6, "2 cdas", 30),

        // Lácteos
        f("Leche entera", "Lácteos", 61, 3.2, 4.8, 3.3, "1 taza", 240),
        f("Leche semidescremada", "Lácteos", 50, 3.3, 4.8, 2, "1 taza", 240),
        f("Leche descremada", "Lácteos", 34, 3.4, 5, 0.1, "1 taza", 240),
        f("Leche de almendra sin azúcar", "Lácteos", 15, 0.6, 0.3, 1.2, "1 taza", 240),
        f("Yogur griego natural sin grasa", "Lácteos", 59, 10.2, 3.6, 0.4, "1 envase", 150),
        f("Yogur natural", "Lácteos", 61, 3.5, 4.7, 3.3, "1 envase", 150),
        f("Queso panela", "Lácteos", 250, 18, 3, 18, "1 rebanada", 30),
        f("Queso Oaxaca", "Lácteos", 300, 22, 2, 23, "1 porción", 30),
        f("Queso cottage", "Lácteos", 98, 11.1, 3.4, 4.3, "½ taza", 113),
        f("Queso manchego", "Lácteos", 376, 25, 1, 30, "1 rebanada", 30),

        // Grasas y semillas
        f("Aceite de oliva", "Grasas y semillas", 884, 0, 0, 100, "1 cda", 14),
        f("Aceite vegetal", "Grasas y semillas", 884, 0, 0, 100, "1 cda", 14),
        f("Mantequilla", "Grasas y semillas", 717, 0.9, 0.1, 81, "1 cda", 14),
        f("Crema de cacahuate", "Grasas y semillas", 588, 25, 20, 50, "1 cda", 16),
        f("Almendras", "Grasas y semillas", 579, 21.2, 21.6, 49.9, "1 puño", 28),
        f("Nueces", "Grasas y semillas", 654, 15.2, 13.7, 65.2, "1 puño", 28),
        f("Cacahuates", "Grasas y semillas", 567, 25.8, 16.1, 49.2, "1 puño", 28),
        f("Pistaches", "Grasas y semillas", 560, 20, 27.2, 45.3, "1 puño", 28),
        f("Semillas de chía", "Grasas y semillas", 486, 16.5, 42.1, 30.7, "1 cda", 12),
        f("Linaza molida", "Grasas y semillas", 534, 18.3, 28.9, 42.2, "1 cda", 10),

        // Bebidas
        f("Café negro", "Bebidas", 2, 0.3, 0, 0, "1 taza", 240),
        f("Jugo de naranja", "Bebidas", 45, 0.7, 10.4, 0.2, "1 vaso", 240),
        f("Refresco de cola", "Bebidas", 42, 0, 10.6, 0, "1 lata", 355),
        f("Cerveza", "Bebidas", 43, 0.5, 3.6, 0, "1 lata", 355),
        f("Agua de sabor (con azúcar)", "Bebidas", 40, 0.1, 10, 0, "1 vaso", 250),

        // Otros
        f("Miel", "Otros", 304, 0.3, 82.4, 0, "1 cda", 21),
        f("Azúcar", "Otros", 387, 0, 100, 0, "1 cdita", 4),
        f("Mermelada", "Otros", 278, 0.4, 69, 0.1, "1 cda", 20),
        f("Chocolate oscuro 70 %", "Otros", 598, 7.8, 45.9, 42.6, "1 cuadro", 10),
        f("Salsa roja o verde", "Otros", 30, 1.5, 6, 0.2, "2 cdas", 30),
        f("Guacamole", "Otros", 155, 2, 8.5, 14, "2 cdas", 30),
        f("Tamal (promedio)", "Otros", 200, 6, 24, 9, "1 pieza", 150),
    ]
}
