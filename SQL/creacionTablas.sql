--Creación de la base de datos:--

CREATE TABLE Usuario (
    id INTEGER PRIMARY KEY AUTOINCREMENT,
    foto BLOB,
    Usuario TEXT UNIQUE NOT NULL,
    Contrasena TEXT NOT NULL
);


CREATE TABLE Alumno (
    idAlum INTEGER PRIMARY KEY,
    foto BLOB,
    idClase TEXT NOT NULL,
    Usuario TEXT UNIQUE NOT NULL,
    FOREIGN KEY (idClase) REFERENCES Clase(idClase),
    FOREIGN KEY (idAlum) REFERENCES Usuario(id)
);


-- CREATE TABLE Opciones_Personalizacion (
--     idOpc INTEGER PRIMARY KEY AUTOINCREMENT,
--     configuracion_1 BOOLEAN
-- );
--
--
-- CREATE TABLE Alumno_Tiene_Opciones (
--     idAlum INTEGER,
--     idOpc INTEGER,
--     PRIMARY KEY (idAlum, idOpc),
--     FOREIGN KEY (idAlum) REFERENCES Alumno(idAlum),
--     FOREIGN KEY (idOpc) REFERENCES Opciones_Personalizacion(idOpc)
-- );


CREATE TABLE Tutor (
    idTutor INTEGER PRIMARY KEY,
    foto BLOB,
    Usuario TEXT UNIQUE NOT NULL,
    Contrasena TEXT NOT NULL,
    FOREIGN KEY (idTutor) REFERENCES Usuario(id)
);


CREATE TABLE Profesor (
    idTutor INTEGER PRIMARY KEY,
    idClase TEXT,
    FOREIGN KEY (idTutor) REFERENCES Tutor(idTutor),
    FOREIGN KEY (idClase) REFERENCES Clase(idClase)
);

CREATE TABLE Familiar (
    idTutor INTEGER PRIMARY KEY,
    FOREIGN KEY (idTutor) REFERENCES Tutor(idTutor)
);

CREATE TABLE Administrador (
    idTutor INTEGER PRIMARY KEY,
    FOREIGN KEY (idTutor) REFERENCES Tutor(idTutor)
);


CREATE TABLE Tutoria (
    idTutor INTEGER,
    idAlum INTEGER,
    PRIMARY KEY (idTutor, idAlum),
    FOREIGN KEY (idTutor) REFERENCES Tutor(idTutor),
    FOREIGN KEY (idAlum) REFERENCES Alumno(idAlum)
);


CREATE TABLE Clase (
    idClase TEXT PRIMARY KEY
);


CREATE TABLE Actividad (
    idActividad INTEGER PRIMARY KEY AUTOINCREMENT,
    idAlum INTEGER NOT NULL,
    Fecha TEXT NOT NULL,
    HoraInicio TEXT NOT NULL,
    HoraFinal TEXT NOT NULL,
    Descripcion TEXT,
    evaluacion TEXT,
    completa BOOLEAN NOT NULL,
    FOREIGN KEY (idAlum) REFERENCES Alumno(idAlum)
);


CREATE TABLE Pictogramas_Disponibles (
    idPict INTEGER PRIMARY KEY AUTOINCREMENT,
    Imagen BLOB NOT NULL,
    Descripcion TEXT NOT NULL
);


CREATE TABLE Actividad_Tiene_Picto (
    idPict INTEGER,
    idActividad INTEGER,
    Orden INTEGER NOT NULL,
    PRIMARY KEY (idPict, idActividad),
    FOREIGN KEY (idPict) REFERENCES Pictogramas_Disponibles(idPict),
    FOREIGN KEY (idActividad) REFERENCES Actividad(idActividad)
);

-- CREATE TABLE PlanB (
--     idPlan INTEGER PRIMARY KEY AUTOINCREMENT,
--     descripcion TEXT NOT NULL
-- );
--
--
-- CREATE TABLE Bateria (
--     idBateria INTEGER PRIMARY KEY AUTOINCREMENT,
--     idTutor INTEGER,
--     publico BOOLEAN NOT NULL,
--     Nombre TEXT NOT NULL,
--     FOREIGN KEY (idTutor) REFERENCES Tutor(idTutor)
-- );
--
--
-- CREATE TABLE Bateria_Planes (
--     idPlan INTEGER,
--     idBateria INTEGER,
--     PRIMARY KEY (idPlan, idBateria),
--     FOREIGN KEY (idPlan) REFERENCES PlanB(idPlan),
--     FOREIGN KEY (idBateria) REFERENCES Bateria(idBateria)
-- );
--
--
-- CREATE TABLE Plan_Tiene_Pictograma (
--     idPlan INTEGER,
--     idPicto INTEGER,
--     orden INTEGER NOT NULL,
--     PRIMARY KEY (idPlan, idPicto),
--     FOREIGN KEY (idPlan) REFERENCES PlanB(idPlan),
--     FOREIGN KEY (idPicto) REFERENCES Pictogramas_Disponibles(idPict)
-- );
